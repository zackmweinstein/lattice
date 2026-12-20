import AppKit
import UniformTypeIdentifiers

extension LibraryView {
    func addMenu(_ sender: Button) {
        let menu = NSMenu()
        menu.add("New reference…", "plus") { [self] in editReference(new: true) }
        menu.add("Import BibTeX…", "square.and.arrow.down") { [self] in importDialog() }
        menu.add("Paste BibTeX", "doc.on.clipboard") { [self] in pasteBib() }
        menu.addItem(.separator())
        menu.add("Connect Firefox…", "globe") { [self] in connectFirefox() }
        menu.show(at: sender)
    }
    func importDialog() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bib") ?? .plainText, .plainText]
        panel.allowsMultipleSelection = true
        panel.prompt = "Import"
        panel.message = scope.id == nil ? "Import references from BibTeX" : "Import references into “\(scopeTitle)”"
        if panel.runModal() == .OK { importFiles(panel.urls) }
    }
    func importFiles(_ files: [URL]) {
        do {
            var batch = BibTeX.Batch()
            for file in files { try batch.append(String(contentsOf: file, encoding: .utf8)) }
            try saveBatch(batch)
        } catch { report(error) }
    }
    func pasteBib() {
        do {
            let raw = NSPasteboard.general.string(forType: .string) ?? ""
            var batch = BibTeX.Batch()
            try batch.append(raw)
            try saveBatch(batch)
        } catch { report(error) }
    }
    func saveBatch(_ batch: BibTeX.Batch) throws {
        guard !batch.papers.isEmpty else {
            message("\(batch.skipped) skipped · Missing title or author")
            return
        }
        try flushNotes()
        let results = try store.ingest(batch.papers, folder: scope.id)
        guard let last = results.last else { return }
        reload(select: [last.id], reveal: true)
        window?.makeFirstResponder(table)
        let counts = Dictionary(grouping: results, by: \.action)
        var report = ["added", "updated", "unchanged"].compactMap { key in
            counts[key].map { "\($0.count) \(key)" }
        }
        if batch.skipped > 0 { report.append("\(batch.skipped) skipped") }
        let imported = Set(results.map(\.id))
        let drafts = papers.filter { $0.isPreprint && imported.contains($0.id) }
        if !drafts.isEmpty {
            publications.enqueue(drafts, in: self)
            report.append("Checking journals…")
        }
        message(report.joined(separator: "  ·  "))
    }

    func exportMenu(_ sender: Button) {
        let menu = NSMenu()
        let rows = selected
        if !rows.isEmpty { menu.add("Export selection (\(rows.count))…") { [self] in export(rows, name: "References") } }
        if scope != .all {
            let entries = papers.filter { matchesScope($0.id) }
            menu.add("Export “\(scopeTitle)” (\(entries.count))…") { [self] in export(entries, name: scopeTitle) }
        }
        menu.add("Export library (\(papers.count))…") { [self] in export(papers, name: "Library") }
        menu.addItem(.separator())
        menu.add("BibTeX settings…", "slider.horizontal.3") { [self] in showSettings() }
        menu.show(at: sender)
    }
    func exportFolder(_ folder: Folder) {
        export(papers.filter { tree[folder.id]?.contains($0.id) == true }, name: folder.name)
    }
    func bibText(_ rows: [Paper]) throws -> String {
        try flushNotes()
        var result = ""
        for row in rows {
            guard let paper = try store.paper(row.id), let key = keys[row.id] else { continue }
            if !result.isEmpty { result += "\n\n" }
            result += BibTeX.render(paper, key: key, options: options)
        }
        return result + "\n"
    }
    func export(_ rows: [Paper], name: String) {
        guard !rows.isEmpty else { return message("No references to export") }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bib") ?? .plainText]
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-") + ".bib"
        panel.prompt = "Export"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try bibText(rows).write(to: url, atomically: true, encoding: .utf8)
            message("Exported \(rows.count) to \(url.lastPathComponent)")
        } catch { report(error) }
    }
    func copyCitations() {
        let rows = selected
        guard !rows.isEmpty else { return }
        do {
            let text = try bibText(rows)
            let clipboard = NSPasteboard.general
            clipboard.clearContents()
            if clipboard.setString(text, forType: .string) {
                message(rows.count > 1 ? "Copied \(rows.count) BibTeX entries" : "Copied BibTeX")
            } else { message("Couldn’t copy to the clipboard") }
        } catch { report(error) }
    }
    func connectFirefox() {
        do {
            try LibraryPaths.registerFirefox()
            let archive = LibraryPaths.library.appendingPathComponent("Lattice-Firefox.zip")
            guard let bundle = Bundle.main.url(forResource: "Lattice-Firefox", withExtension: "zip") else { throw CocoaError(.fileNoSuchFile) }
            try Data(contentsOf: bundle).write(to: archive, options: .atomic)
            let alert = NSAlert()
            alert.messageText = "Connect Firefox"
            alert.informativeText = """
            Lattice is ready to receive papers on this Mac.

            1. Open about:debugging#/runtime/this-firefox in Firefox.
            2. Click Load Temporary Add-on and select Lattice-Firefox.zip.
            3. Pin Save to Lattice to the toolbar. Click it on an arXiv or journal page to save a paper.

            Temporary add-ons last until Firefox quits. For a permanent installation, submit the ZIP to Mozilla for unlisted signing.
            """
            alert.addButton(withTitle: "Show ZIP in Finder")
            alert.addButton(withTitle: "Done")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([archive])
            }
        } catch { report(error) }
    }
}
