import AppKit

extension LibraryView {
    func emptyState() {
        let w = empty.width
        guard w > 0 else { return }
        empty.subviews = []
        lastEmptySize = empty.bounds.size
        let first = papers.isEmpty
        let searching = !search.stringValue.isEmpty
        let y = max(0, floor((empty.height - (first ? 275 : 198)) / 2))
        let graphic: NSView = first ? Mark() : icon(searching ? "magnifyingglass" : "folder", 34, .dim)
        let text = first ? "Build your library" : searching ? "No matches" : "No references here"
        let title = label(text, first ? 25 : 20, .ink, .semibold)
        let help = label(first ? "Save papers from Firefox or import a BibTeX file."
                         : searching ? "Try a different title, author, year, DOI or citation key."
                         : scope == .unfiled ? "All your references have a folder." : "Drag references here or import a BibTeX file.", 14, .soft)
        title.alignment = .center
        help.alignment = .center
        empty.add(graphic, title, help)
        graphic.place(w/2 - 34, y, 68, 68)
        title.place(12, y + 88, w - 24, 34)
        help.place(5, y + 129, w - 10, 24)
        if first {
            let load = Button("  Import BibTeX", "square.and.arrow.down", color: .night, fill: .blue)
            let connect = Button("  Connect Firefox", "globe", color: .ink, fill: .tile)
            let manual = Button("Add a reference manually", color: .sky, size: 12)
            load.run = { [weak self] _ in self?.importDialog() }
            connect.run = { [weak self] _ in self?.connectFirefox() }
            manual.run = { [weak self] _ in self?.editReference(new: true) }
            load.place(w/2 - 163, y + 181, 151, 39)
            connect.place(w/2, y + 181, 163, 39)
            manual.place(w/2 - 99, y + 234, 198, 30)
            empty.add(load, connect, manual)
        } else {
            let reset = Button(searching ? "Clear search" : "All References", color: .sky)
            reset.run = { [weak self] _ in
                guard let self else { return }
                self.choose(searching ? self.scope : .all)
            }
            reset.place(w/2 - 70, y + 169, 140, 29)
            empty.add(reset)
        }
    }

    // Fit whole author names into three lines. The full list is always in Edit.
    static func byline(_ authors: [String], width: CGFloat) -> String {
        let font = NSFont.systemFont(ofSize: 13)
        let size = NSSize(width: max(width, 1), height: .greatestFiniteMagnitude)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        var limit = min(12, authors.count)
        while limit > 1 {
            let text = AuthorNames.byline(authors, limit: limit)
            let rect = text.boundingRect(with: size, options: [.usesLineFragmentOrigin, .usesFontLeading],
                                         attributes: [.font: font])
            if rect.height <= 3 * lineHeight { return text }
            limit -= 1
        }
        return AuthorNames.byline(authors, limit: limit)
    }

    func drawDetails() {
        let w = detailScroll.contentSize.width
        guard w > 120 else { return }
        lastDetailWidth = w
        let editingNotes = window?.firstResponder === notes
        let range = notes.selectedRange()
        let offset = detailScroll.contentView.bounds.origin
        info.subviews = []
        let x: CGFloat = 21, inner = w - 2*x
        var y: CGFloat = 9

        func line(_ string: String, _ size: CGFloat = 13, _ color: NSColor = .soft,
                  _ weight: NSFont.Weight = .regular, left: CGFloat = 0, math: Bool = false) {
            let field = label(string, size, color, weight)
            field.isSelectable = true
            field.usesSingleLineMode = false
            field.maximumNumberOfLines = 0
            field.lineBreakMode = .byWordWrapping
            if math { field.attributedStringValue = MathText.render(string, font: field.font!, color: color) }
            field.preferredMaxLayoutWidth = inner - left
            let h = ceil(field.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: inner - left, height: 100000)).height)
            field.place(x + left, y, inner - left, h + 1)
            info.add(field)
            y += h + 1
        }
        func divider() {
            y += 18
            let v = Canvas(.edge)
            v.place(x, y, inner, 1)
            info.add(v)
            y += 17
        }
        func entry(_ name: String, _ value: String, url: URL? = nil) {
            guard !value.isEmpty else { return }
            let field = label(name, 12, .dim, .medium)
            field.place(x, y + 1, 81, 18)
            info.add(field)
            if let url {
                let button = Button(value, color: .sky, size: 12.5, hint: url.absoluteString)
                button.alignment = .left
                button.run = { _ in NSWorkspace.shared.open(url) }
                button.place(x + 83, y - 3, inner - 83, 24)
                info.add(button)
                y += 18
            } else { line(value, 13, .ink, left: 83) }
            y += 8
        }
        func section(_ text: String) {
            let field = label(text, 13, .ink, .semibold)
            field.place(x, y, inner - 65, 19)
            info.add(field)
            y += 28
        }

        if let p = detail {
            line(p.title, 18, .ink, .semibold, math: true)
            if !p.authors.isEmpty {
                y += 10
                line(Self.byline(p.authors, width: inner - 5), 13, .soft)
            }
            divider()
            entry("Journal", p.journal)
            entry("Date", p.dateLabel)
            entry("Volume", p.volume + (p.number.isEmpty ? "" : "  (\(p.number))"))
            entry("Pages", p.pages)
            entry("DOI", p.doi, url: p.primaryLink)
            entry("arXiv", p.arxiv, url: p.preprintLink)
            if p.doi.isEmpty, let url = Paper.webURL(p.url), url != p.preprintLink {
                entry("URL", url.host ?? p.url, url: url)
            }
            entry("Citation key", keys[p.id] ?? "")
            let folderControl = Button("", "plus", color: .sky, hint: "Manage folders")
            folderControl.place(w - x - 25, y - 4, 25, 24)
            folderControl.run = { [weak self] sender in
                let menu = NSMenu()
                self?.membershipMenu(menu, ids: [p.id])
                menu.show(at: sender)
            }
            let name = label("Folders", 12, .dim, .medium)
            name.place(x, y, 80, 18)
            let assigned = folders.filter { members[p.id]?.contains($0.id) == true }.map(\.name)
            let value = label(assigned.isEmpty ? "Unfiled" : assigned.joined(separator: ", "), 13, .soft)
            value.toolTip = value.stringValue
            value.place(x + 83, y, inner - 112, 19)
            info.add(name, value, folderControl)
            y += 12
            divider()
            saved.place(w - x - 78, y + 1, 78, 17)
            info.add(saved)
            section("Notes")
            let box = scroller(notes, color: .side)
            box.paint(.side, radius: 8, border: .edge)
            box.place(x, y, inner, 102)
            notes.setFrameSize(NSSize(width: box.contentSize.width, height: max(notes.height, 102)))
            notes.minSize = NSSize(width: 0, height: 102)
            notes.setAccessibilityLabel("Reference notes")
            info.add(box)
            y += 124
            if !p.abstract.isEmpty {
                section("Abstract")
                line(p.abstract, 13.5, .soft, math: true)
            }
        } else {
            y += 23
            let count = table.numberOfSelectedRows
            if count == 0 {
                line("Select a reference to see its details.", 14)
            } else {
                line("\(count) references selected", 17, .ink, .semibold)
                y += 12
                line("Press ⌘C to copy all selected entries as BibTeX.")
                y += 21
                let organize = Button("  Manage folders", "folder", color: .sky, fill: .tile)
                organize.run = { [weak self] sender in
                    guard let self else { return }
                    let menu = NSMenu()
                    self.membershipMenu(menu, ids: self.selected.map(\.id))
                    menu.show(at: sender)
                }
                organize.place(x, y, inner, 34)
                info.add(organize)
                y += 34
            }
        }
        info.setFrameSize(NSSize(width: w, height: y + 22))
        detailScroll.contentView.scroll(to: offset)
        if editingNotes && detail != nil {
            window?.makeFirstResponder(notes)
            notes.setSelectedRange(range)
        }
    }
}
