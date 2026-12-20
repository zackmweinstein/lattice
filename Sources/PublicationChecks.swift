import AppKit

// File imports enqueue preprints only. An explicit retry can also refresh the
// title and authors of a previously matched paper using its saved journal DOI.
@MainActor
final class PublicationChecks {
    var client = PublicationLookup()
    private var queued: [Paper] = []
    private var outstanding: Set<Int64> = []
    private var checked = 0, matched = 0, failed = 0
    private var needsRefresh = false
    private(set) var running = false

    var progress: String {
        "Checking journals  \(checked)/\(checked + outstanding.count)"
    }

    func enqueue(_ papers: [Paper], in library: LibraryView) {
        for p in papers where p.canCheckPublication && outstanding.insert(p.id).inserted {
            queued.append(p)
        }
        guard !running, !queued.isEmpty else { return }
        running = true
        checked = 0
        matched = 0
        failed = 0
        Task {
            while !queued.isEmpty {
                let batch = queued
                queued = []
                await client.check(batch) { [self] source, result in
                    await MainActor.run { self.received(result, for: source, in: library) }
                }
            }
            running = false
            if needsRefresh { library.reload(); needsRefresh = false }
            let summary = matched == 1 ? "1 journal match" : "\(matched) journal matches"
            let unavailable = failed > 0 ? "  ·  \(failed) unavailable" : ""
            library.message("\(checked) checked  ·  \(summary)" + unavailable)
        }
    }

    private func received(_ result: Result<Paper?, Error>, for source: Paper, in library: LibraryView) {
        outstanding.remove(source.id)
        checked += 1
        do {
            if let publication = try result.get() {
                try library.flushNotes()
                if let survivor = try library.store.applyPublication(publication, to: source) {
                    matched += 1
                    needsRefresh = true
                    // Always reflect ID changes and the current inspector immediately.
                    if survivor != source.id || library.detail?.id == survivor {
                        let selection = library.selected.map { $0.id == source.id ? survivor : $0.id }
                        library.reload(select: selection)
                        needsRefresh = false
                    }
                }
            }
        } catch {
            failed += 1
        }
        // Coalesce other changes even when a large selection is being checked.
        if needsRefresh && checked % 8 == 0 { library.reload(); needsRefresh = false }
        if library.messageTimer?.isValid != true { library.statusText() }
    }
}
