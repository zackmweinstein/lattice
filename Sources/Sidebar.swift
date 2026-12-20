import AppKit

private final class FolderRow: Canvas {
    weak var library: LibraryView?
    let scope: Scope
    let folder: Folder?
    let selected: Bool

    init(_ library: LibraryView, _ scope: Scope, _ title: String, _ image: String, _ count: Int,
         folder: Folder? = nil, depth: Int = 0, disclosure: Bool = false) {
        self.library = library
        self.scope = scope
        self.folder = folder
        self.selected = library.scope == scope
        super.init()
        paint(selected ? .focus : .clear, radius: 8)
        let x: CGFloat = folder == nil ? 11 : 22 + CGFloat(min(depth, 5)) * 12
        if let id = scope.id, disclosure {
            let arrow = icon(library.closed.contains(id) ? "chevron.right" : "chevron.down", 10, .soft)
            arrow.place(x - 19, 9, 17, 16)
            add(arrow)
        }
        let tint: NSColor = selected ? .sky : .soft
        let glyph = icon(image, 14, tint)
        let name = label(title, 13, selected ? .sky : .ink, selected ? .semibold : .regular)
        let total = label(String(count), 12, selected ? .sky : .dim)
        total.alignment = .right
        let tw = max(18, ceil(total.intrinsicContentSize.width) + 4)
        glyph.place(x, 7, 19, 20)
        name.place(x + 26, 8, 153 - x - tw, 19)
        total.place(183 - tw, 9, tw, 18)
        add(glyph, name, total)
        toolTip = title
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        if folder != nil { registerForDraggedTypes([draggedPaper]) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {
        guard let library else { return }
        if let id = scope.id, library.folders.contains(where: { $0.parent == id }),
           convert(event.locationInWindow, from: nil).x < subviews[0].frame.maxX + 2 {
            if !library.closed.insert(id).inserted { library.closed.remove(id) }
            library.preferences.set(Array(library.closed), forKey: "collapsed")
            library.drawSidebar()
        } else { library.choose(scope) }
    }
    override func accessibilityPerformPress() -> Bool { library?.choose(scope); return true }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let library, let folder else { return nil }
        let menu = NSMenu()
        menu.add("New subfolder…", "folder.badge.plus") { library.folderDialog(parent: folder.id) }
        menu.add("Rename…", "pencil") { library.folderDialog(existing: folder) }
        menu.add("Export folder…", "square.and.arrow.up") { library.exportFolder(folder) }
        menu.addItem(.separator())
        menu.add("Delete folder…", "trash") { library.deleteFolder(folder) }
        return menu
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        layer?.backgroundColor = NSColor.focus.cgColor
        layer?.borderColor = NSColor.sky.cgColor
        layer?.borderWidth = 1
        return .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) {
        layer?.borderWidth = 0
        layer?.backgroundColor = (selected ? NSColor.focus : .clear).cgColor
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        draggingExited(sender)
        guard let folder, let items = sender.draggingPasteboard.pasteboardItems else { return false }
        let ids = items.compactMap { $0.string(forType: draggedPaper).flatMap(Int64.init) }
        guard !ids.isEmpty else { return false }
        library?.assign(ids, folder, true)
        return true
    }
}

extension LibraryView {
    func choose(_ scope: Scope) {
        self.scope = scope
        search.stringValue = ""
        drawSidebar()
        filter(select: [])
        window?.makeFirstResponder(table)
    }
    func drawSidebar() {
        folderList.subviews = []
        var y: CGFloat = 0
        func row(_ v: NSView) {
            v.place(10, y, 195, 35)
            folderList.add(v)
            y += 38
        }
        row(FolderRow(self, .all, "All References", "books.vertical", papers.count))
        row(FolderRow(self, .unfiled, "Unfiled", "tray", papers.count - members.count))
        y += 21
        folderTitle.place(22, y + 6, 122, 18)
        newFolder.place(171, y, 28, 28)
        folderList.add(folderTitle, newFolder)
        y += 34
        if folders.isEmpty {
            let button = Button(" New folder", "folder.badge.plus", color: .dim)
            button.alignment = .left
            button.run = { [weak self] _ in self?.folderDialog() }
            button.place(22, y, 168, 31)
            folderList.add(button)
            y += 37
        }
        visitFolders(visibleOnly: true) { f, depth in
            row(FolderRow(self, .folder(f.id), f.name, "folder", tree[f.id]?.count ?? 0, folder: f,
                          depth: depth, disclosure: folders.contains { $0.parent == f.id }))
        }
        folderList.setFrameSize(NSSize(width: 215, height: y + 10))
    }

    func visitFolders(visibleOnly: Bool, _ block: (Folder, Int) -> Void) {
        let groups = Dictionary(grouping: folders, by: \.parent)
        func visit(_ parent: Int64?, depth: Int) {
            for f in groups[parent] ?? [] {
                block(f, depth)
                if !visibleOnly || !closed.contains(f.id) { visit(f.id, depth: depth + 1) }
            }
        }
        visit(nil, depth: 0)
    }

    func membershipMenu(_ menu: NSMenu, ids: [Int64]) {
        visitFolders(visibleOnly: false) { f, depth in
            let count = ids.filter { members[$0]?.contains(f.id) == true }.count
            let item = menu.add(f.name, "folder") { [self] in assign(ids, f, count != ids.count) }
            item.indentationLevel = min(15, depth)
            item.state = count == 0 ? .off : count == ids.count ? .on : .mixed
        }
        if !folders.isEmpty { menu.addItem(.separator()) }
        menu.add("New folder with selection…", "folder.badge.plus") { [self] in folderDialog(adding: ids) }
    }

    func assign(_ ids: [Int64], _ folder: Folder, _ include: Bool) {
        do {
            try store.setMembership(ids, folder: folder.id, included: include)
            reload()
            message((include ? "Added to " : "Removed from ") + folder.name)
        } catch { report(error) }
    }
    func folderDialog(parent: Int64? = nil, existing: Folder? = nil, adding ids: [Int64] = []) {
        let alert = NSAlert()
        alert.messageText = existing != nil ? "Rename folder" : parent == nil ? "New folder" : "New subfolder"
        let field = NSTextField(string: existing?.name ?? "")
        field.placeholderString = "Folder name"
        field.frame = NSRect(x: 0, y: 0, width: 270, height: 25)
        alert.accessoryView = field
        alert.addButton(withTitle: existing == nil ? "Create" : "Rename")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            if let existing {
                try store.renameFolder(existing.id, name: field.stringValue)
            } else {
                let id = try store.addFolder(field.stringValue, parent: parent)
                if let parent { closed.remove(parent) }
                if !ids.isEmpty { try store.setMembership(ids, folder: id, included: true) }
                if sidebarHidden { toggleSidebar() }
            }
            reload()
        } catch { report(error) }
    }
    func deleteFolder(_ folder: Folder) {
        let alert = NSAlert()
        alert.messageText = "Delete “\(folder.name)”?"
        alert.informativeText = "This deletes the folder and its subfolders. All references and notes stay in your library."
        alert.addButton(withTitle: "Delete folder").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do { try store.deleteFolder(folder.id); reload() } catch { report(error) }
    }
}
