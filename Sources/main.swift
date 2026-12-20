import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow!
    var library: LibraryView!
    var pendingFiles: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        do { library = LibraryView(store: try LibraryPaths.openStore()) }
        catch {
            let alert = NSAlert(error: error)
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1250, height: 788),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Lattice"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = .canvas
        window.minSize = NSSize(width: 962, height: 591)
        window.contentView = library
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("Lattice Library")
        installMenus()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(captureNotification(_:)),
            name: LibraryPaths.captured, object: nil, suspensionBehavior: .deliverImmediately)
        library.reload()
        receivedCapture()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(library.table)
        do { try LibraryPaths.registerFirefox() }
        catch { library.message("Use Connect Firefox to complete setup") }
        if !pendingFiles.isEmpty { library.importFiles(pendingFiles); pendingFiles = [] }
    }

    @MainActor @objc func captureNotification(_ note: Notification) { receivedCapture() }
    @MainActor func receivedCapture() {
        guard library != nil, NSApp.modalWindow == nil else { return }
        do {
            if let id = try library.store.consumeCapture() {
                library.reload(select: [id], reveal: true)
                library.message("Saved from Firefox")
                // The add-on may supply arXiv's byline alongside journal data.
                // Verify that pair by DOI without blocking the Firefox save.
                if let paper = library.selected.first, paper.published, paper.canCheckPublication {
                    library.publications.enqueue([paper], in: library)
                }
                window.makeFirstResponder(library.table)
                if !window.isVisible && !window.isMiniaturized { window.orderFront(nil) }
            }
        } catch { library.report(error) }
    }
    func applicationDidBecomeActive(_ notification: Notification) { receivedCapture() }
    func windowDidBecomeKey(_ notification: Notification) { receivedCapture() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window?.makeKeyAndOrderFront(nil)
        return true
    }
    func application(_ sender: NSApplication, open urls: [URL]) {
        if let library { library.importFiles(urls) }
        else { pendingFiles += urls }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        do { try library.flushNotes(); return true }
        catch { library.report(error); return false }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        do { try library?.flushNotes(); return .terminateNow }
        catch { library.report(error); return .terminateCancel }
    }

    func installMenus() {
        let app = NSMenu()
        NSApp.mainMenu = app
        let main = app.child("Lattice")
        main.addItem(withTitle: "About Lattice", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        main.addItem(.separator())
        main.add("BibTeX Settings…") { [self] in library.showSettings() }.keyEquivalent = ","
        main.add("Connect Firefox…") { [self] in library.connectFirefox() }
        main.addItem(.separator())
        main.addItem(withTitle: "Hide Lattice", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        main.addItem(withTitle: "Quit Lattice", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = app.child("File")
        file.add("New Reference…") { [self] in library.editReference(new: true) }.keyEquivalent = "n"
        file.add("New Folder…") { [self] in library.folderDialog() }.keyEquivalent = "N"
        file.addItem(.separator())
        file.add("Import BibTeX…") { [self] in library.importDialog() }.keyEquivalent = "i"
        file.add("Export Selection…") { [self] in library.export(library.selected, name: "References") }.keyEquivalent = "E"
        file.add("Export Current Collection…") { [self] in
            library.export(library.papers.filter { library.matchesScope($0.id) }, name: library.scopeTitle)
        }
        file.addItem(.separator())
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = app.child("Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.add("Edit Reference…") { [self] in library.editReference() }.keyEquivalent = "e"
        edit.add("Find…") { [self] in window.makeFirstResponder(library.search); library.search.selectText(nil) }.keyEquivalent = "f"
        let view = app.child("View")
        let toggle = view.add("Toggle Sidebar") { [self] in library.toggleSidebar() }
        toggle.keyEquivalent = "s"
        toggle.keyEquivalentModifierMask = [.command, .option]
        let details = view.add("Toggle Details") { [self] in library.toggleDetails() }
        details.keyEquivalent = "i"
        details.keyEquivalentModifierMask = [.command, .option]
        view.add("All References") { [self] in library.choose(.all) }.keyEquivalent = "1"
        let win = app.child("Window")
        win.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        win.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        NSApp.windowsMenu = win
    }
}

// The field editor handles standard copy and paste while the user is typing.
extension LibraryView {
    @objc func copy(_ sender: Any?) { copyCitations() }
    @objc func paste(_ sender: Any?) { pasteBib() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
#if TESTING
try MainActor.assumeIsolated { try runIntegration(delegate) }
#else
app.setActivationPolicy(.regular)
app.run()
#endif
