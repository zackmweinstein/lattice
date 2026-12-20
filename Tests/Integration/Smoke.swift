import AppKit

@MainActor
func runIntegration(_ delegate: AppDelegate) throws {
    let work = LibraryPaths.support
    precondition(ProcessInfo.processInfo.environment["LATTICE_TEST_HOME"] != nil)
    if CommandLine.arguments.count > 1 {
        try measureWindow(delegate, seed: Int(CommandLine.arguments[1]))
        return
    }
    NSApp.appearance = NSAppearance(named: .darkAqua)
    let store = try LibraryPaths.openStore()
    let view = LibraryView(store: store)
    // No network access or user library changes during the UI test.
    view.publications.client = PublicationLookup { request in
        guard let url = request.url else { fatalError() }
        if url.host == "export.arxiv.org" {
            precondition(url.query?.contains("id_list=2602.12345&") == true)
            return Data("""
            <feed xmlns:arxiv="http://arxiv.org/schemas/atom">
              <entry><id>https://arxiv.org/abs/2602.12345v1</id><arxiv:doi>10.1103/Example.56</arxiv:doi></entry>
            </feed>
            """.utf8)
        }
        precondition(url.host == "api.crossref.org")
        if url.path == "/works/10.1103/Sample" {
            return Data("""
            {"message":{"DOI":"10.1103/Sample","type":"journal-article","container-title":["Physical Review Letters"],
              "title":["Journal title from Firefox"],"author":[{"family":"Doe","given":"Nina"},{"family":"Zhou","given":"Mei"}],
              "published":{"date-parts":[[2026,10]]}}}
            """.utf8)
        }
        precondition(url.path == "/works/10.1103/Example.56")
        return Data("""
        {"message":{"DOI":"10.1103/Example.56","type":"journal-article","container-title":["Physical Review B"],
          "title":["Published version"],"author":[{"family":"Shah","given":"Sam"},{"family":"Lee","given":"Ada"}],
          "volume":"104","page":"021005","published":{"date-parts":[[2026,5]]}}}
        """.utf8)
    }
    delegate.library = view
    let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1250, height: 788), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    win.titlebarAppearsTransparent = true
    delegate.window = win
    win.contentView = view
    func waitForChecks() {
        let deadline = Date().addingTimeInterval(3)
        while view.publications.running && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        precondition(!view.publications.running)
    }
    func screenshot(_ name: String, _ v: NSView) throws {
        v.layoutSubtreeIfNeeded()
        guard let bitmap = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: bitmap)
        let data = bitmap.representation(using: .png, properties: [:])!
        try data.write(to: work.appendingPathComponent(name + ".png"))
    }

    view.reload()
    try screenshot("Welcome", view)
    let f = try store.addFolder("Topological phases", parent: nil)
    let g = try store.addFolder("Spin liquids", parent: f)
    let h = try store.addFolder("New manuscript", parent: nil)
    let titles = ["Anyon condensation and the confinement transition", "Universal conductivity at a quantum critical point", "Long-range order in a layered antiferromagnet", "Emergent symmetries in strongly correlated systems", "Electronic structure in a twisted bilayer", "A model for non-equilibrium spin dynamics", "Non-Abelian anyons in two dimensions", "Microscopic signatures of fractionalization", "Transport at the edge of a topological insulator", "Entanglement in frustrated quantum magnets", "A theory of quantized Hall conductance in two-dimensional crystals"]
    let extra = ["Chiral dynamics of interacting spins", "Confinement in the frustrated square lattice", "Fractionalized excitations at finite temperature", "Order by disorder and the spin Hall effect", "Single-particle spectral functions in a magnetic field", "Emergent gauge fields in three dimensions", "Anisotropic exchange and monopole dynamics", "Edge currents in a bilayer system", "Topological transitions in disordered systems", "An effective field theory of ferromagnets", "Strong correlations in hybrid quantum devices", "Boundary modes in periodically driven systems", "An exactly solvable model of a spin ice", "Optical signatures of quantum geometry", "Numerical study of an interacting chain", "Two-dimensional electron systems at high fields", "Long-range entanglement in chiral spin systems", "The role of thermal fluctuations", "A lattice theory of two-dimensional metals", "Gapless states on the honeycomb lattice"]
    let authors = [["A. Wang", "T. Smith"], ["T. Yamamoto", "S. Kim", "M. Andrew"], ["S. Friesen"], ["L. Harris", "E. Zimmerman"], ["K. Wang", "T. Patel", "W. Li", "A. Thomson"], ["K. Smith", "A. Liu"], ["M. Lopez", "Y. Davis", "M. Kumar"]]
    var rows = (extra + titles).enumerated().map { i, title in
        Paper(title: title, authors: authors[i % authors.count], abstract: "We study a family of two-dimensional quantum models. The behavior of the edge modes reveals a close connection between the bulk energy gap and the topological invariant.", journal: ["Nature Physics", "Physical Review B", "Physical Review Letters"][i % 3], year: String(2015+i%11), volume: "119", number: "4", pages: "041301", doi: "10.0000/Example-\(i)", arxiv: "2501.999\(i)", notes: "Compare the finite-size scaling in Fig. 2 with our numerical results.")
    }
    for i in rows.indices { rows[i].month = i % 7 == 0 ? "" : String(1 + (i * 5) % 12) }
    rows[rows.count - 1].month = "November"
    rows[rows.count - 1].authors = ["Lee, Maya", "Jian Wu", "Hall, Adam P."]
    rows[rows.count - 1].title = #"{Q}uantum {transport} in a $\mathbb{Z}_2$ spin liquid"#
    rows[rows.count - 1].abstract = #"We calculate $\sigma_{xy}$ in a spin-$\frac{1}{2}$ model. Below $T_c$, the response scales as $T^2$ and the gap $\Delta$ remains finite as $T \to 0$."#
    let ids = try store.ingest(rows).map(\.id)
    try store.setMembership(Array(ids.suffix(5)), folder: g, included: true)
    try store.setMembership(Array(ids.suffix(3)), folder: h, included: true)
    try store.setMembership([ids[0], ids.last!], folder: f, included: true)
    view.reload(select: [ids.last!])
    try screenshot("Library", view)
    let labels = view.info.subviews.compactMap { $0 as? NSTextField }.map(\.stringValue)
    let dateCell = view.table.view(atColumn: 2, row: 0, makeIfNecessary: true)!
    precondition(dateCell.subviews.compactMap { $0 as? NSTextField }.first?.stringValue == "Nov 2023")
    precondition(labels.contains("Nov 2023") && view.sort.title.hasPrefix("Sort by date added"))
    precondition(labels.contains("Maya Lee, Jian Wu, and Adam P. Hall"))
    precondition(labels.contains("Nat. Phys."))
    precondition(labels.contains { $0.contains("σxy") && $0.contains("Δ") })
    precondition(LibraryView.byline(Array(repeating:"Fisher, Matthew P. A.", count:40), width:265).hasSuffix("et al."))
    if let frame = win.contentView?.superview {
        for v in [view.search, view.addButton, view.detailsToggle, view.toggle, view.exportButton, view.editButton] {
            let point = v.convert(NSPoint(x:v.width/2, y:v.height/2), to: frame.superview)
            precondition(frame.hitTest(point) === v, "Control blocked by title bar")
        }
    }
    let fits = Int(view.list.contentSize.height / view.table.rowHeight)
    print("Visible whole rows", fits)
    precondition(fits >= 25 && view.table.numberOfRows > fits)
    // A real AppKit field editor must remain entirely between the two buttons.
    win.makeFirstResponder(view.search)
    guard let editor = view.search.currentEditor() as? NSTextView else { fatalError("Search cannot receive keyboard input") }
    editor.insertText("Quantum transport", replacementRange: editor.selectedRange())
    try screenshot("Search", view)
    let rect = editor.visibleRect
    let field = editor.convert(rect, to: view.searchBox)
    precondition(view.searchIcon.frame.maxX <= field.minX && field.maxX <= view.clearSearch.frame.minX)
    precondition(view.search.stringValue == "Quantum transport" && view.visible.count == 1)
    precondition(!view.clearSearch.isHidden)
    let cell = view.table.view(atColumn: 1, row: 0, makeIfNecessary: true)!
    let listTitle = cell.subviews.compactMap { $0 as? NSTextField }.first!.stringValue
    precondition(listTitle == "Quantum transport in a ℤ2 spin liquid")
    precondition(cell.toolTip == #"Quantum transport in a $\mathbb{Z}_2$ spin liquid"#)
    let citation = try view.bibText(view.selected)
    precondition(citation.contains(#"title = {{{Q}uantum {transport} in a $\mathbb{Z}_2$ spin liquid}}"#))
    editor.insertText(String(repeating: "abc", count: 70), replacementRange: editor.selectedRange())
    try screenshot("SearchLong", view)
    precondition(editor.convert(editor.visibleRect, to: view.searchBox).minX >= view.searchIcon.frame.maxX)
    view.clearSearch.performClick(nil)
    precondition(view.clearSearch.isHidden && view.search.stringValue.isEmpty && view.visible.count == ids.count)
    win.makeFirstResponder(view.table)
    let folderRows = view.papers.filter { view.tree[f]?.contains($0.id) == true }
    let exported = try BibTeX.parse(view.bibText(folderRows))
    precondition(exported.count == 6 && Set(exported.map(\.doi)).count == 6)
    print("details",view.detail?.title ?? "none")
    precondition(view.detail?.id == ids.last)
    precondition(view.tree[f]?.count == 6)
    precondition(view.detail?.primaryLink?.host == "doi.org")
    precondition(view.detail?.preprintLink?.host == "arxiv.org")
    view.toggleDetails()
    try screenshot("Wide", view)
    precondition(view.inspector.isHidden && view.center.width == view.width - view.sidebar.width)
    precondition(view.selected.first?.id == ids.last)
    view.toggleSidebar()
    try screenshot("ListOnly", view)
    precondition(view.center.width == view.width)
    view.toggleDetails()
    view.toggleSidebar()
    view.layoutSubtreeIfNeeded()
    precondition(!view.inspector.isHidden && view.detail?.id == ids.last)
    let settings = BibDialog(view.options, paper: view.detail, summaries: view.papers)
    try screenshot("Settings", settings.panel)
    win.setContentSize(NSSize(width: 962, height: 591))
    try screenshot("Compact", view)
    let mouse = NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
    view.sort.mouseEntered(with: mouse)
    view.setOrder(.title)
    try screenshot("SortTitle", view)
    let titleWidth = view.sort.width
    view.setOrder(.date)
    try screenshot("SortDate", view)
    precondition(view.sort.width > titleWidth + 30 && view.sort.frame.minX > view.heading.frame.maxX)
    precondition(view.sort.title.hasPrefix("Sort by publication date"))
    precondition(!view.table.tableColumns[2].isHidden && view.selected.first?.id == ids.last!)
    let dates = view.visible.map(\.publicationDate)
    precondition(zip(dates, dates.dropFirst()).allSatisfy { $0 >= $1 })
    view.sort.mouseExited(with: mouse)
    view.setOrder(.newest)
    win.makeFirstResponder(view.table)
    var target = win.firstResponder
    while let responder = target, !responder.responds(to: #selector(NSText.copy(_:))) {
        target = responder.nextResponder
    }
    print("Copy action recipient", target as Any)
    precondition(target === view)
    view.notes.string = "My notes"
    view.textDidChange(Notification(name: NSText.didChangeNotification))
    view.table.selectRowIndexes(IndexSet([0,1]), byExtendingSelection: false)
    view.showSelection()
    precondition(view.selected.count == 2)
    let bib = try view.bibText(view.selected)
    let parsed = try BibTeX.parse(bib)
    precondition(parsed.count == 2)
    let edited = try store.paper(ids.last!)
    precondition(edited?.notes == "My notes")
    view.choose(.folder(f))
    precondition(view.visible.count == 6)
    view.search.stringValue = "no-match"
    view.filter(select: [])
    precondition(view.visible.isEmpty)
    let helper = Process()
    helper.executableURL = work.appendingPathComponent("Host")
    helper.arguments = ["manifest.json", LibraryPaths.extensionID]
    let input = Pipe(), output = Pipe()
    helper.standardInput = input
    helper.standardOutput = output
    try helper.run()
    let payload = try JSONSerialization.data(withJSONObject: ["title":"A new paper from Firefox", "authors":["N. Doe"], "arxiv":"2601.01234", "type":"misc"])
    var size = UInt32(payload.count)
    try input.fileHandleForWriting.write(contentsOf: Data(bytes: &size, count: 4) + payload)
    helper.waitUntilExit()
    let response = output.fileHandleForReading.readDataToEndOfFile()
    let json = try JSONSerialization.jsonObject(with: response.dropFirst(4)) as! [String:Any]
    precondition(json["ok"] as? Bool == true)
    delegate.receivedCapture()
    precondition(view.detail?.arxiv == "2601.01234")
    precondition(view.search.stringValue.isEmpty && view.scope == .all)
    let captureBib = try view.bibText(view.selected)
    precondition(captureBib.hasPrefix("@article{") && captureBib.contains("journal = {arXiv:2601.01234}"))
    precondition(captureBib.contains("url = {https://arxiv.org/abs/2601.01234}"))
    let replacement = Paper(title:"A new paper from Firefox", journal:"Physical Review Letters",
                            year:"2026", doi:"10.1103/Sample", arxiv:"2601.01234")
    let updated = try store.ingest([replacement], capture: true)
    delegate.receivedCapture()
    precondition(updated[0].action == "updated" && view.detail?.journal == "Phys. Rev. Lett.")
    waitForChecks()
    precondition(view.detail?.title == "Journal title from Firefox" && view.detail?.dateLabel == "Oct 2026")
    precondition(view.detail?.authors == ["Doe, Nina", "Zhou, Mei"])
    let finalBib = try view.bibText(view.selected)
    precondition(finalBib.contains("journal = {Phys. Rev. Lett.}") && !finalBib.contains("journal = {arXiv:"))

    // REVTeX footnotes can occupy a whole file or appear between real citations.
    let footnotes = work.appendingPathComponent("notes.bib")
    let mixed = work.appendingPathComponent("manuscript.bib")
    try #"@misc{Note1, note={For a derivation, see Sec.~\ref{app}.}}"#
        .write(to: footnotes, atomically: true, encoding: .utf8)
    try """
    @article{paper, title={A finite size estimate}, author={Jane Doe}, year={2025}}
    @misc{Note2, note={Temperatures are expressed in {K}.}}
    @misc{draft, title={Spin noise}, author={A. Lee}, eprint={2602.12345}, archivePrefix={arXiv}}
    @article{incomplete, title={Title only}}
    """.write(to: mixed, atomically: true, encoding: .utf8)

    let folder = try store.addFolder("BibTeX imports", parent: nil)
    view.reload()
    view.choose(.folder(folder))
    let before = view.papers.count
    view.importFiles([footnotes, mixed])
    precondition(view.status.stringValue.contains("3 skipped"))
    precondition(view.papers.count == before + 2 && view.scope == .folder(folder))
    precondition(Set(view.visible.map(\.key)) == ["paper", "draft"])
    precondition(view.detail?.arxiv == "2602.12345" && view.detail?.type == "article")
    let imported = Set(view.visible.map(\.id))
    let selectedDraft = view.detail?.id
    view.importFiles([footnotes, mixed])
    precondition(view.status.stringValue.contains("3 skipped"))
    precondition(view.papers.count == before + 2 && Set(view.visible.map(\.id)) == imported)
    view.importFiles([footnotes])
    precondition(view.status.stringValue.contains("1 skipped"))
    precondition(view.detail?.id == selectedDraft && view.papers.count == before + 2)
    precondition(view.publications.running)
    view.notes.string = "A note during lookup"
    view.textDidChange(Notification(name: NSText.didChangeNotification))
    waitForChecks()
    precondition(view.detail?.id == selectedDraft)
    precondition(view.detail?.notes == "A note during lookup" && view.detail?.key == "draft")
    precondition(view.detail?.doi == "10.1103/Example.56" && view.detail?.journal == "Phys. Rev. B")
    precondition(view.detail?.dateLabel == "May 2026" && view.detail?.arxiv == "2602.12345")
    precondition(view.detail?.title == "Published version" && view.detail?.authors == ["Shah, Sam", "Lee, Ada"])
    let revisedBib = try view.bibText(view.selected)
    precondition(revisedBib.contains("title = {{Published version}}") && revisedBib.contains("author = {Shah, Sam and Lee, Ada}"))
    precondition(view.papers.count == before + 2 && view.visible.count == 2 && view.scope == .folder(folder))
    view.importFiles([mixed])
    precondition(!view.publications.running, "Published references were queued again")
    var stale = view.detail!
    stale.title = "Outdated title"
    stale.authors = ["A. Lee"]
    try store.update(stale)
    view.reload()
    let menu = view.referenceMenu()
    let retry = menu.indexOfItem(withTitle: "Check for publication")
    precondition(retry >= 0)
    menu.performActionForItem(at: retry)
    waitForChecks()
    precondition(view.detail?.title == "Published version" && view.detail?.authors == ["Shah, Sam", "Lee, Ada"])
    print("Search editing, title display, folders, BibTeX, Firefox handoff, and publication updates passed.")
}
