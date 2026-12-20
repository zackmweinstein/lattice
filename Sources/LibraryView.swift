import AppKit

enum Scope: Equatable {
    case all, unfiled, folder(Int64)
    var id: Int64? { if case let .folder(id) = self { return id }; return nil }
}

enum Order: String, CaseIterable {
    case newest = "Date added", date = "Publication date", title = "Title", author = "Author", journal = "Journal"
}

class LibraryView: Canvas {
    let store: Store
    let publications = PublicationChecks()
    var papers: [Paper] = []
    var visible: [Paper] = []
    var folders: [Folder] = []
    var members: [Int64:Set<Int64>] = [:]
    var tree: [Int64:Set<Int64>] = [:] // All papers in a folder, including descendants.
    var keys: [Int64:String] = [:]
    var options = BibOptions()
    var scope = Scope.all
    var order = Order.newest
    var closed = Set<Int64>()
    var sidebarHidden = false
    var detailsHidden = false
    var refreshing = false
    let noteUndo = UndoManager()
    var noteID: Int64?
    var noteDirty = false
    var noteTimer: Timer?
    var messageTimer: Timer?
    var preferences: UserDefaults { .standard }

    let sidebar = Canvas(.side), folderList = Canvas()
    lazy var sidebarScroll = scroller(folderList)
    let toggle = Button("", "sidebar.left", hint: "Toggle sidebar  ⌘⌥S")
    let detailsToggle = Button("", "sidebar.right", hint: "Toggle details  ⌥⌘I")
    let settings = Button("  BibTeX settings", "slider.horizontal.3", hint: "BibTeX settings  ⌘,")
    let firefox = Button("", "globe", iconSize: 16, hint: "Connect Firefox")
    let folderTitle = label("FOLDERS", 11, .dim, .semibold)
    let newFolder = Button("", "plus", hint: "New folder")
    let sidebarRule = Canvas(.edge), bottomRule = Canvas(.edge)

    let center = Canvas(.canvas)
    let searchBox = Canvas()
    // Keep both icons outside the editable area, including while the field
    // editor is scrolling a long query.
    let searchIcon = Button("", "magnifyingglass", iconSize: 13, hint: "Search references  ⌘F")
    let search = NSTextField()
    let clearSearch = Button("", "xmark.circle.fill", color: .dim, hint: "Clear search")
    let addButton = Button(" Add", "plus", color: .night, fill: .blue, iconSize: 13, hint: "Add or import references")
    let exportButton = Button("", "square.and.arrow.up", color: .soft, fill: .tile, iconSize: 16, hint: "Export as BibTeX")
    let heading = label("", 21, .ink, .semibold)
    let sort = Button("Sort by date added", "chevron.down", size: 12, iconSize: 10, hint: "Sort references")
    let topLine = Canvas(.edge), bottomLine = Canvas(.edge)
    let table = PaperTable()
    lazy var list = scroller(table, color: .canvas)
    let empty = Canvas(.canvas)
    let status = label("", 12, .dim)
    let selection = label("", 12, .sky)
    let inspector = Canvas(.panel), info = Canvas()
    lazy var detailScroll = scroller(info)
    let inspectorRule = Canvas(.edge), copyRule = Canvas(.edge)
    let editButton = Button(" Edit", "pencil", color: .sky, hint: "Edit reference  ⌘E")
    let detailTitle = label("Details", 15, .ink, .semibold)
    let copyButton = Button("  Copy BibTeX      ⌘C", "doc.on.doc", color: .night, fill: .blue, hint: "Copy the selected references")
    let notes = textArea()
    let saved = label("", 11, .dim)
    var detail: Paper?
    var lastDetailWidth: CGFloat = 0
    var lastEmptySize = NSSize.zero

    var selected: [Paper] { table.selectedRowIndexes.compactMap { $0 < visible.count ? visible[$0] : nil } }
    var scopeTitle: String {
        switch scope {
        case .all: return "All References"
        case .unfiled: return "Unfiled"
        case .folder(let id): return folders.first { $0.id == id }?.name ?? "Folder"
        }
    }

    init(store: Store) {
        self.store = store
        super.init(.canvas)
        if let data = preferences.data(forKey: "bibOptions"),
           let value = try? JSONDecoder().decode(BibOptions.self, from: data) { options = value }
        let savedOrder = preferences.string(forKey: "sort") ?? ""
        order = savedOrder == "Year" ? .date : Order(rawValue: savedOrder) ?? .newest
        sidebarHidden = preferences.bool(forKey: "sidebarHidden")
        detailsHidden = preferences.bool(forKey: "detailsHidden")
        closed = Set((preferences.array(forKey: "collapsed") as? [NSNumber] ?? []).map { $0.int64Value })
        add(sidebar, center, inspector, toggle, detailsToggle)
        sidebar.add(sidebarScroll, settings, firefox, sidebarRule, bottomRule)
        center.add(searchBox, exportButton, addButton, heading, sort, topLine, list, empty, status, selection, bottomLine)
        inspector.add(detailScroll, editButton, detailTitle, inspectorRule, copyButton, copyRule)
        table.setup(self)
        notes.delegate = self
        saved.alignment = .right
        selection.alignment = .right
        settings.alignment = .left
        sort.imagePosition = .imageTrailing
        sort.alignment = .center
        searchBox.paint(.side, radius: 9, border: .edge)
        searchBox.add(searchIcon, search, clearSearch)
        searchIcon.run = { [weak self] _ in self?.search.selectText(nil) }
        clearSearch.run = { [weak self] _ in self?.resetSearch() }
        clearSearch.isHidden = true
        search.isBezeled = false
        search.isBordered = false
        search.usesSingleLineMode = true
        search.cell?.isScrollable = true
        search.alignment = .left
        search.isAutomaticTextCompletionEnabled = false
        search.drawsBackground = false
        search.focusRingType = .none
        search.textColor = .ink
        search.font = .systemFont(ofSize: 14)
        search.placeholderString = "Search references    ⌘F"
        search.setAccessibilityLabel("Search references")
        search.delegate = self
        toggle.run = { [weak self] _ in self?.toggleSidebar() }
        detailsToggle.run = { [weak self] _ in self?.toggleDetails() }
        settings.run = { [weak self] _ in self?.showSettings() }
        firefox.run = { [weak self] _ in self?.connectFirefox() }
        newFolder.run = { [weak self] _ in self?.folderDialog() }
        sort.run = { [weak self] in self?.sortMenu($0) }
        exportButton.run = { [weak self] in self?.exportMenu($0) }
        addButton.run = { [weak self] in self?.addMenu($0) }
        editButton.run = { [weak self] _ in self?.editReference() }
        copyButton.run = { [weak self] _ in self?.copyCitations() }
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let w = width, h = height, left: CGFloat = sidebarHidden ? 0 : 216
        let right: CGFloat = papers.isEmpty || detailsHidden ? 0 : min(398, max(302, floor((w - left) * 0.335)))
        let mid = w - left - right
        sidebar.isHidden = sidebarHidden
        sidebar.place(0, 0, 216, h)
        // Leave the upper left corner clear for the standard window buttons.
        toggle.place(sidebarHidden ? 84 : 166, 10, 34, 34)
        sidebarRule.place(215, 0, 1, h)
        sidebarScroll.place(0, 56, 215, h - 113)
        bottomRule.place(16, h - 56, 183, 1)
        settings.place(18, h - 44, 145, 32)
        firefox.place(167, h - 44, 32, 32)
        center.place(left, 0, mid, h)
        let start: CGFloat = sidebarHidden ? 126 : 18
        let actions = mid - (detailsHidden && !papers.isEmpty ? 43 : 0)
        searchBox.place(start, 10, actions - start - 146, 34)
        searchIcon.place(5, 4, 26, 26)
        search.place(34, 8, searchBox.width - 66, 21)
        clearSearch.place(searchBox.width - 30, 4, 26, 26)
        exportButton.place(actions - 136, 10, 34, 34)
        addButton.place(actions - 92, 10, 74, 34)
        let sortWidth = ceil(sort.intrinsicContentSize.width) + 14
        sort.place(mid - 11 - sortWidth, 55, sortWidth, 26)
        heading.place(17, 54, sort.frame.minX - 24, 29)
        topLine.place(0, 91, mid, 1)
        list.place(0, 92, mid, h - 131)
        table.fit(list.contentSize.width)
        empty.place(0, 92, mid, h - 131)
        bottomLine.place(0, h - 39, mid, 1)
        status.place(20, h - 28, mid - 130, 19)
        selection.place(mid - 112, h - 28, 92, 19)

        detailsToggle.isHidden = papers.isEmpty
        detailsToggle.place(w - 51, 10, 34, 34)
        detailsToggle.contentTintColor = detailsHidden ? .sky : .soft
        inspector.isHidden = right == 0
        inspector.place(w - right, 0, right, h)
        inspectorRule.place(0, 0, 1, h)
        detailTitle.place(21, 17, right - 145, 22)
        editButton.place(right - 117, 12, 60, 31)
        detailScroll.place(1, 50, right - 1, h - 121)
        copyRule.place(1, h - 71, right - 1, 1)
        copyButton.place(21, h - 54, right - 42, 37)
        if !inspector.isHidden && lastDetailWidth != detailScroll.contentSize.width { drawDetails() }
        if !empty.isHidden && lastEmptySize != empty.bounds.size { emptyState() }
    }

    func reload(select ids: [Int64]? = nil, reveal: Bool = false) {
        let keep = ids ?? selected.map(\.id)
        do {
            try flushNotes()
            papers = try store.papers()
            folders = try store.folders()
            members = try store.memberships()
            tree = [:]
            let parents = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0.parent) })
            for (paper, direct) in members {
                for folder in direct {
                    var current: Int64? = folder
                    while let id = current {
                        guard tree[id, default: []].insert(paper).inserted else { break }
                        current = parents[id] ?? nil
                    }
                }
            }
            keys = BibTeX.keys(for: papers, options: options)
            if let folder = scope.id, parents[folder] == nil { scope = .all }
            if reveal {
                search.stringValue = ""
                if !keep.contains(where: { matchesScope($0) }) { scope = .all }
            }
            drawSidebar()
            filter(select: keep, reveal: reveal)
        } catch { report(error) }
    }

    func matchesScope(_ id: Int64) -> Bool {
        switch scope {
        case .all: return true
        case .unfiled: return members[id] == nil
        case .folder(let f): return tree[f]?.contains(id) ?? false
        }
    }
    func filter(select ids: [Int64], reveal: Bool = false) {
        clearSearch.isHidden = search.stringValue.isEmpty
        let words = search.stringValue.split(whereSeparator: \.isWhitespace).map(String.init)
        visible = papers.filter { p in
            guard matchesScope(p.id) else { return false }
            if words.isEmpty { return true }
            let text = [TitleText.display(p.title), p.authors.joined(separator: " "), p.year, p.journal, p.doi, p.arxiv, keys[p.id] ?? ""].joined(separator: " ")
            return words.allSatisfy { text.localizedStandardContains($0) }
        }
        switch order {
        case .newest: break
        case .date:
            let byDate = visible.map { ($0.publicationDate, $0) }
            visible = byDate.sorted { $0.0 > $1.0 }.map(\.1)
        case .title:
            let byTitle = visible.map { (TitleText.display($0.title), $0) }
            visible = byTitle.sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }.map(\.1)
        case .author:
            let byName = visible.map { (AuthorNames.surname($0.authors.first ?? ""), $0) }
            visible = byName.sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }.map(\.1)
        case .journal: visible.sort { $0.journal.localizedCaseInsensitiveCompare($1.journal) == .orderedAscending }
        }
        heading.stringValue = scopeTitle
        heading.toolTip = scopeTitle
        let sortLabel = "Sort by " + order.rawValue.lowercased()
        sort.title = sortLabel + "  "
        sort.setAccessibilityLabel(sortLabel)
        sort.isHidden = papers.isEmpty
        exportButton.isEnabled = !papers.isEmpty
        refreshing = true
        table.reloadData()
        let wanted = Set(ids)
        var indexes = IndexSet(visible.indices.filter { wanted.contains(visible[$0].id) })
        if indexes.isEmpty && !visible.isEmpty { indexes.insert(0) }
        table.selectRowIndexes(indexes, byExtendingSelection: false)
        if let first = indexes.first, reveal || first == 0 { table.scrollRowToVisible(first) }
        refreshing = false
        empty.isHidden = !visible.isEmpty
        list.isHidden = !empty.isHidden
        needsLayout = true
        layoutSubtreeIfNeeded()
        if !empty.isHidden { emptyState() }
        showSelection()
    }

    func showSelection() {
        guard !refreshing else { return }
        do {
            try flushNotes()
            let count = table.numberOfSelectedRows
            detail = count == 1 && !detailsHidden ? try store.paper(visible[table.selectedRow].id) : nil
            let samePaper = noteID != nil && noteID == detail?.id
            noteID = detail?.id
            if !samePaper || notes.string != detail?.notes {
                notes.string = detail?.notes ?? ""
                noteUndo.removeAllActions()
                saved.stringValue = ""
            }
            selection.stringValue = count > 0 ? "\(count) selected" : ""
            editButton.isHidden = count != 1
            copyButton.isEnabled = count > 0
            statusText()
            if !inspector.isHidden {
                drawDetails()
                if !samePaper {
                    detailScroll.contentView.scroll(to: .zero)
                    detailScroll.reflectScrolledClipView(detailScroll.contentView)
                }
            }
        } catch { report(error) }
    }

    func statusText() {
        messageTimer?.invalidate()
        status.textColor = .dim
        let n = visible.count
        status.stringValue = "\(n) " + (n == 1 ? "reference" : "references")
        if publications.running { status.stringValue += "  ·  " + publications.progress }
    }
    func message(_ text: String) {
        messageTimer?.invalidate()
        status.textColor = .mint
        status.stringValue = text
        messageTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in self?.statusText() }
    }

    func report(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Lattice couldn’t finish that action"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    func toggleSidebar() {
        sidebarHidden.toggle()
        preferences.set(sidebarHidden, forKey: "sidebarHidden")
        needsLayout = true
    }

    func toggleDetails() {
        do { try flushNotes() } catch { return report(error) }
        window?.makeFirstResponder(table)
        detailsHidden.toggle()
        preferences.set(detailsHidden, forKey: "detailsHidden")
        needsLayout = true
        layoutSubtreeIfNeeded()
        showSelection()
    }

    func setOrder(_ item: Order) {
        order = item
        preferences.set(order.rawValue, forKey: "sort")
        filter(select: selected.map(\.id), reveal: true)
    }

    func sortMenu(_ sender: Button) {
        let menu = NSMenu()
        for item in Order.allCases {
            menu.add(item.rawValue) { [self] in
                setOrder(item)
            }.state = order == item ? .on : .off
        }
        menu.show(at: sender)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedFiles(sender).isEmpty ? [] : .copy
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = droppedFiles(sender)
        guard !files.isEmpty else { return false }
        importFiles(files)
        return true
    }
    func droppedFiles(_ sender: NSDraggingInfo) -> [URL] {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly:true]) as? [URL]
        return (urls ?? []).filter { $0.pathExtension.lowercased() == "bib" }
    }
}

extension LibraryView: NSTextFieldDelegate, NSTextViewDelegate {
    private func resetSearch() {
        search.stringValue = ""
        filter(select: [])
        window?.makeFirstResponder(search)
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard control === search else { return false }
        if command == #selector(NSResponder.cancelOperation(_:)), !search.stringValue.isEmpty {
            resetSearch()
            return true
        }
        if command == #selector(NSResponder.insertNewline(_:)) || command == #selector(NSResponder.cancelOperation(_:)) {
            window?.makeFirstResponder(table)
            return true
        }
        return false
    }
    func undoManager(for view: NSTextView) -> UndoManager? { noteUndo }
    func controlTextDidChange(_ obj: Notification) { filter(select: []) }
    func textDidChange(_ notification: Notification) {
        guard noteID != nil else { return }
        noteDirty = true
        saved.stringValue = "Saving…"
        noteTimer?.invalidate()
        noteTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            do { try self?.flushNotes() } catch { self?.report(error) }
        }
    }
    func flushNotes() throws {
        noteTimer?.invalidate()
        guard noteDirty, let id = noteID else { return }
        try store.updateNotes(id, notes: notes.string)
        noteDirty = false
        saved.stringValue = "Saved"
    }
}
