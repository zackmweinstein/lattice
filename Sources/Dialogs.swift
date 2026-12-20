import AppKit

// Use native modal panels for the two occasional editing tasks.
class Dialog: NSPanel {
    let panel = Canvas(.panel)
    let save = NSButton(title: "Save", target: nil, action: nil)
    let cancel = NSButton(title: "Cancel", target: nil, action: nil)
    let warning = label("", 12, NSColor(0xffa7a4))
    var commit: (() throws -> Void)?

    init(title: String, size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        self.title = title
        isReleasedWhenClosed = false
        titlebarAppearsTransparent = true
        contentView = panel
        panel.add(warning, save, cancel)
        save.place(size.width - 113, size.height - 50, 96, 34)
        cancel.place(size.width - 209, size.height - 50, 94, 34)
        warning.place(24, size.height - 44, size.width - 240, 23)
        save.target = self
        save.action = #selector(accept)
        save.keyEquivalent = "\r"
        cancel.target = self
        cancel.action = #selector(dismissPanel)
        cancel.keyEquivalent = "\u{1b}"
        center()
    }
    @objc func accept() {
        do {
            try commit?()
            NSApp.stopModal(withCode: .OK)
        } catch {
            warning.stringValue = error.localizedDescription
            warning.toolTip = warning.stringValue
        }
    }
    @objc func dismissPanel() { NSApp.stopModal(withCode: .cancel) }
    override func cancelOperation(_ sender: Any?) { dismissPanel() }
    func showDialog() -> Bool {
        let ok = NSApp.runModal(for: self) == .OK
        orderOut(nil)
        commit = nil
        return ok
    }
}

private func input(_ container: NSView, _ value: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) -> NSTextField {
    let field = NSTextField(string: value)
    field.isAutomaticTextCompletionEnabled = false
    field.bezelStyle = .roundedBezel
    field.font = .systemFont(ofSize: 13)
    field.place(x, y, w, 26)
    field.cell?.isScrollable = true
    field.cell?.wraps = false
    container.add(field)
    return field
}

private final class ReferenceDialog: Dialog {
    var fields: [WritableKeyPath<Paper, String>:NSTextField] = [:]
    let authors = textArea(), abstract = textArea(), paperTitle = textArea()
    let type = NSComboBox()
    let original: Paper

    init(_ p: Paper) {
        original = p
        super.init(title: p.id == 0 ? "New reference" : "Edit reference", size: NSSize(width: 610, height: 609))
        let form = Canvas()
        form.setFrameSize(NSSize(width: 604, height: 675))
        let scroll = scroller(form)
        scroll.place(0, 7, 610, 542)
        panel.add(scroll)
        func heading(_ title: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) {
            let field = label(title, 12, .soft, .medium)
            form.add(field)
            field.place(x, y, w, 17)
        }
        func row(_ title: String, _ key: WritableKeyPath<Paper,String>, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) {
            heading(title, x, y, w)
            let field = input(form, p[keyPath: key], x, y + 20, w)
            field.setAccessibilityLabel(title)
            fields[key] = field
        }
        func area(_ title: String, _ field: NSTextView, _ value: String, _ y: CGFloat, _ h: CGFloat) {
            heading(title, 24, y, 560)
            field.string = value
            field.setAccessibilityLabel(title)
            let scroll = scroller(field, color: .side)
            scroll.place(24, y + 20, 558, h)
            scroll.paint(.side, radius: 7, border: .edge)
            field.setFrameSize(NSSize(width: 558, height: h))
            field.minSize = NSSize(width: 0, height: h)
            form.add(scroll)
        }
        area("Title  *", paperTitle, p.title, 0, 55)
        area("Authors  ·  one per line or separated by semicolons", authors, p.authors.joined(separator: "\n"), 85, 62)
        row("Journal", \.journal, 24, 180, 355)
        row("Year", \.year, 390, 180, 92)
        row("Month", \.month, 493, 180, 89)
        row("Volume", \.volume, 24, 237, 115)
        row("Issue", \.number, 151, 237, 104)
        row("Pages or article number", \.pages, 267, 237, 315)
        row("DOI", \.doi, 24, 294, 310)
        row("arXiv ID", \.arxiv, 346, 294, 236)
        row("URL", \.url, 24, 351, 558)
        row("Citation key  ·  optional", \.key, 24, 408, 193)
        row("Publisher", \.publisher, 229, 408, 191)
        heading("Entry type", 432, 408, 150)
        type.addItems(withObjectValues: ["article", "misc", "book", "incollection", "inproceedings", "phdthesis", "techreport", "unpublished"])
        type.stringValue = p.type
        type.place(432, 428, 150, 26)
        form.add(type)
        area("Abstract", abstract, p.abstract, 469, 162)
        initialFirstResponder = paperTitle
    }

    func result() throws -> Paper {
        var p = original
        for (key, field) in fields { p[keyPath: key] = field.stringValue }
        p.title = paperTitle.string.components(separatedBy: .newlines).joined(separator: " ")
        p.authors = authors.string.components(separatedBy: CharacterSet.newlines.union(CharacterSet(charactersIn: ";")))
        p.abstract = abstract.string
        p.type = type.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !p.type.isEmpty && p.type.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            throw NSError(domain: "Lattice", code: 1, userInfo: [NSLocalizedDescriptionKey:"Use letters for the BibTeX entry type."])
        }
        return p
    }
}

final class BibDialog: Dialog, NSTextFieldDelegate {
    var checkboxes: [String:NSButton] = [:]
    let preview = textArea(editable: false, size: 12)
    let preprintURL = NSButton(checkboxWithTitle: "Include URL for arXiv preprints", target: nil, action: nil)
    let originalKeys = NSButton(checkboxWithTitle: "Keep imported and manually assigned keys", target: nil, action: nil)
    var pattern: NSTextField!
    let sample: Paper
    let summaries: [Paper]
    private var previousKey: (pattern: String, keep: Bool, key: String)?

    init(_ options: BibOptions, paper: Paper?, summaries: [Paper] = []) {
        self.summaries = summaries
        sample = paper ?? Paper(id: 1, title: "Quantum transport in layered materials",
            authors: ["Lee, A.", "Patel, N."], journal: "Phys. Rev. B", year: "2024", volume: "110", pages: "012345")
        super.init(title: "BibTeX settings", size: NSSize(width: 657, height: 563))
        let heading = label("Citation key", 15, .ink, .semibold)
        heading.place(24, 5, 350, 21)
        pattern = input(panel, options.pattern, 24, 33, 609)
        pattern.delegate = self
        pattern.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        pattern.placeholderString = BibOptions().pattern
        pattern.setAccessibilityLabel("Citation key pattern")
        initialFirstResponder = pattern
        let meanings = ["First author’s surname", "Year", "First significant title word", "Journal initials", "Authors’ surname initials"]
        var x: CGFloat = 24
        for (i, token) in BibOptions.tokens.enumerated() {
            let b = Button(token, color: .sky, fill: .tile, size: 12, hint: meanings[i])
            b.run = { [weak self] _ in self?.insert(token) }
            let w = ceil(b.intrinsicContentSize.width) + 19
            b.place(x, 68, w, 25)
            panel.add(b)
            x += w + 7
        }
        originalKeys.place(24, 104, 590, 23)
        originalKeys.state = options.useOriginalKeys ? .on : .off
        originalKeys.target = self
        originalKeys.action = #selector(refresh)
        let included = label("Include fields", 15, .ink, .semibold)
        included.place(24, 146, 420, 22)
        preprintURL.place(399, 144, 234, 23)
        preprintURL.state = (options.preprintURL ?? true) ? .on : .off
        preprintURL.target = self
        preprintURL.action = #selector(refresh)
        panel.add(heading, originalKeys, included, preprintURL)
        let names = ["doi":"DOI", "url":"Other URLs", "archiveprefix":"Archive prefix", "eprint":"arXiv / eprint",
                     "note":"My notes", "extra":"Other metadata"]
        for (i, field) in BibOptions.availableFields.enumerated() {
            let box = NSButton(checkboxWithTitle: names[field] ?? field.capitalized, target: self, action: #selector(refresh))
            box.state = options.fields.contains(field) ? .on : .off
            box.place(24 + CGFloat(i % 4)*155, 176 + CGFloat(i/4)*27, 154, 23)
            checkboxes[field] = box
            panel.add(box)
        }
        let subtitle = label(paper == nil ? "Example" : "Preview", 15, .ink, .semibold)
        subtitle.place(24, 299, 340, 20)
        let output = scroller(preview, color: .side)
        output.paint(.side, radius: 8, border: .edge)
        output.place(24, 327, 609, 170)
        preview.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        preview.textColor = .sky
        preview.setFrameSize(output.contentSize)
        let reset = Button("Restore defaults", color: .sky, size: 12)
        reset.run = { [weak self] _ in
            guard let self else { return }
            let defaults = BibOptions()
            self.pattern.stringValue = defaults.pattern
            self.preprintURL.state = .on
            self.originalKeys.state = defaults.useOriginalKeys ? .on : .off
            for (name, box) in self.checkboxes { box.state = defaults.fields.contains(name) ? .on : .off }
            self.refresh()
        }
        reset.place(19, 514, 119, 29)
        panel.add(subtitle, output, reset)
        refresh()
    }
    func insert(_ token: String) {
        makeFirstResponder(pattern)
        if let editor = pattern.currentEditor() as? NSTextView {
            editor.insertText(token, replacementRange: editor.selectedRange())
        } else { pattern.stringValue += token }
        refresh()
    }
    var result: BibOptions {
        let value = pattern.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return BibOptions(fields: Set(checkboxes.compactMap { $0.value.state == .on ? $0.key : nil }),
                          pattern: value.isEmpty ? BibOptions().pattern : value, useOriginalKeys: originalKeys.state == .on,
                          preprintURL: preprintURL.state == .on)
    }
    func controlTextDidChange(_ obj: Notification) { refresh() }
    @objc func refresh() {
        let options = result
        if previousKey?.pattern != options.pattern || previousKey?.keep != options.useOriginalKeys {
            let rows = summaries.isEmpty ? [sample] : summaries
            let key = BibTeX.keys(for: rows, options: options)[sample.id] ?? ""
            previousKey = (options.pattern, options.useOriginalKeys, key)
        }
        preview.string = BibTeX.render(sample, key: previousKey?.key ?? "", options: options)
        preview.scrollToBeginningOfDocument(nil)
    }
}

extension LibraryView {
    func editReference(new: Bool = false) {
        guard new || table.numberOfSelectedRows == 1 else { return }
        do {
            try flushNotes()
            guard let p = new ? Paper() : try selected.first.flatMap({ try store.paper($0.id) }) else { return }
            let dialog = ReferenceDialog(p)
            var id = p.id
            var result = ""
            dialog.commit = { [unowned dialog, self] in
                let value = try dialog.result()
                if new {
                    let item = try store.ingest([value], folder: scope.id)[0]
                    id = item.id
                    result = item.action
                } else {
                    guard try store.paper(id) == p else {
                        throw NSError(domain: "Lattice", code: 2, userInfo: [NSLocalizedDescriptionKey:"This reference changed. Reopen it to edit the new version."])
                    }
                    try store.update(value)
                }
            }
            if dialog.showDialog() {
                reload(select: [id], reveal: true)
                if result == "unchanged" { message("Already in your library") }
                if result == "updated" { message("Updated the existing reference") }
                window?.makeFirstResponder(table)
            }
        } catch { report(error) }
    }
    func showSettings() {
        do {
            try flushNotes()
            let current = try selected.first.flatMap { try store.paper($0.id) }
            let panel = BibDialog(options, paper: current, summaries: current == nil ? [] : papers)
            if panel.showDialog() {
                options = panel.result
                preferences.set(try JSONEncoder().encode(options), forKey: "bibOptions")
                reload()
            }
        } catch { report(error) }
    }
}
