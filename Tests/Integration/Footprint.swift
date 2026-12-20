import AppKit

// Measure the main window with its list populated, independent of parsing and
// insertion. Run once to seed the library, then again in a fresh process.
func measureWindow(_ delegate: AppDelegate, seed: Int?) throws {
    let store = try LibraryPaths.openStore()
    if let seed {
        for page in 0..<(seed/100) {
            let rows = (0..<100).map { i in
                Paper(title: "The ground state of a quantum magnet in two dimensions (\(page*100+i))",
                      authors: ["A. Smith", "B. Lee", "C. Chen"], abstract: String(repeating: "Long abstract. ", count: 150),
                      journal: "Physical Review Letters", year: "2026", volume: "123", pages: "123456",
                      doi: "10.0000/sample.\(page*100+i)")
            }
            _ = try store.ingest(rows)
        }
        return
    }
    NSApp.appearance = NSAppearance(named: .darkAqua)
    let view = LibraryView(store: store)
    let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1250, height: 788),
                       styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    win.contentView = view
    delegate.window = win
    delegate.library = view
    delegate.installMenus()
    autoreleasepool {
        view.reload()
        view.layoutSubtreeIfNeeded()
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
        }
    }
    var stats = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: stats) / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS)
    print("\(view.papers.count) references, physical footprint \(Double(stats.phys_footprint)/1048576) MiB (offscreen)")
}
