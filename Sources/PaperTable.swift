import AppKit

let draggedPaper = NSPasteboard.PasteboardType("org.lattice.paper")

final class PaperTable: NSTableView {
    weak var library: LibraryView?
    func setup(_ library: LibraryView) {
        self.library = library
        for (title, width) in [("Authors", 168), ("Title", 420), ("Date", 86)] {
            let column = NSTableColumn(identifier: .init(title))
            column.title = title
            column.minWidth = 86
            column.width = CGFloat(width)
            column.resizingMask = title == "Title" ? .autoresizingMask : []
            addTableColumn(column)
        }
        allowsColumnReordering = false
        headerView = nil
        style = .plain
        intercellSpacing = .zero
        rowHeight = 23
        backgroundColor = .canvas
        allowsMultipleSelection = true
        allowsEmptySelection = true
        usesAlternatingRowBackgroundColors = false
        focusRingType = .none
        columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        dataSource = library
        delegate = library
        target = self
        doubleAction = #selector(openPaper)
        setDraggingSourceOperationMask(.copy, forLocal: true)
    }
    func fit(_ width: CGFloat) {
        guard width > 250 else { return }
        let columns = tableColumns
        let authorWidth = min(260, max(135, floor(width * 0.28)))
        if columns[0].width != authorWidth { columns[0].width = authorWidth }
        let space = width - columns[0].width - columns[2].width
        if columns[1].width != space { columns[1].width = space }
    }
    @objc private func openPaper() {
        guard clickedRow >= 0 else { return }
        library?.openSelected()
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let i = row(at: convert(event.locationInWindow, from: nil))
        guard i >= 0 else { return nil }
        if !isRowSelected(i) { selectRowIndexes(IndexSet(integer: i), byExtendingSelection: false) }
        window?.makeFirstResponder(self)
        return library?.referenceMenu()
    }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: library?.openSelected()
        case 51, 117: library?.deleteSelection()
        default: super.keyDown(with: event)
        }
    }
}

private final class Row: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        NSColor.focus.setFill()
        bounds.fill()
        NSColor.blue.setFill()
        NSRect(x: 0, y: 0, width: 3, height: height).fill()
    }
    override func drawBackground(in dirtyRect: NSRect) {
        if let table = superview as? NSTableView, table.row(for: self) % 2 == 1 {
            NSColor.stripe.setFill()
            bounds.fill()
        }
    }
}

private final class PaperCell: Canvas {
    let field: NSTextField
    let column: String
    private var names: [String] = []
    private var authorCount = 0
    init(_ column: String) {
        self.column = column
        field = label("", column == "Title" ? 13 : 12.5, column == "Title" ? .ink : .soft)
        super.init()
        if column == "Date" {
            field.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            field.alignment = .right
        }
        add(field)
    }
    required init?(coder: NSCoder) { fatalError() }
    func display(_ p: Paper) {
        switch column {
        case "Authors":
            names = p.authors.prefix(3).map(AuthorNames.short)
            authorCount = p.authors.count
            toolTip = AuthorNames.byline(p.authors, limit: 25)
            needsLayout = true
        case "Date": field.stringValue = p.dateLabel; toolTip = p.journal
        default:
            let title = TitleText.display(p.title)
            toolTip = title
            // Only typeset visible rows with inline math, never the full library.
            if title.contains("$") || title.contains(#"\("#) || title.contains(#"\["#) || title.contains(#"\ensuremath"#) {
                field.attributedStringValue = MathText.render(title, font: .systemFont(ofSize: 13), color: .ink)
            } else {
                field.stringValue = title
            }
        }
    }
    override func layout() {
        super.layout()
        let left: CGFloat = column == "Authors" ? 16 : 6
        let right: CGFloat = column == "Date" ? 16 : 5
        if column == "Authors" {
            // Prefer complete names to a clipped final initial.
            var candidate = ""
            for count in (1..<(names.count + 1)).reversed() {
                let more = count < authorCount ? " et al." : ""
                candidate = names.prefix(count).joined(separator: ", ") + more
                let textWidth = candidate.size(withAttributes: [.font: field.font!]).width
                if ceil(textWidth) + 6 <= width - left - right { break }
            }
            if field.stringValue != candidate { field.stringValue = candidate }
        }
        let h = field.intrinsicContentSize.height
        field.place(left, floor((height - h) / 2), width - left - right, h)
    }
}

extension LibraryView: NSTableViewDelegate, NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int { visible.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let id = NSUserInterfaceItemIdentifier("row")
        let view = (tableView.makeView(withIdentifier: id, owner: nil) as? Row) ?? Row()
        view.identifier = id
        return view
    }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let id = tableColumn?.identifier else { return nil }
        let view = (tableView.makeView(withIdentifier: id, owner: nil) as? PaperCell) ?? PaperCell(id.rawValue)
        view.identifier = id
        view.display(visible[row])
        return view
    }
    func tableViewSelectionDidChange(_ notification: Notification) { showSelection() }
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        let item = NSPasteboardItem()
        item.setString(String(visible[row].id), forType: draggedPaper)
        return item
    }
    func openSelected() {
        guard let p = selected.first else { return }
        if let link = p.primaryLink { NSWorkspace.shared.open(link) }
        else { message("No link saved. Add a DOI, URL or arXiv ID in Edit.") }
    }
    func referenceMenu() -> NSMenu {
        let menu = NSMenu()
        let picked = selected
        let ids = picked.map(\.id)
        if picked.count == 1, let p = picked.first {
            if let link = p.primaryLink {
                menu.add(link == p.preprintLink ? "Open on arXiv" : "Open paper", "arrow.up.right.square") { NSWorkspace.shared.open(link) }
            }
            if let link = p.preprintLink, link != p.primaryLink {
                menu.add("Open on arXiv", "link") { NSWorkspace.shared.open(link) }
            }
            menu.add("Edit reference…", "pencil") { [self] in editReference() }
            menu.addItem(.separator())
        }
        if picked.contains(where: \.canCheckPublication) {
            menu.add("Check for publication", "arrow.clockwise") { [self] in
                publications.enqueue(picked, in: self)
                statusText()
            }
        }
        menu.add("Copy BibTeX", "doc.on.doc") { [self] in copyCitations() }
        menu.add("Export selection…", "square.and.arrow.up") { [self] in export(picked, name: "References") }
        menu.addItem(.separator())
        membershipMenu(menu.child("Folders", "folder"), ids: ids)
        menu.add("Delete from library…", "trash") { [self] in deleteSelection() }
        return menu
    }

    func deleteSelection() {
        let ids = selected.map(\.id)
        guard !ids.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = ids.count == 1 ? "Delete this reference?" : "Delete \(ids.count) references?"
        alert.informativeText = "This permanently removes the selected references and their notes from the entire library."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try flushNotes()
            try store.delete(ids)
            reload()
        } catch { report(error) }
    }
}
