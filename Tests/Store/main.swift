import Foundation

func check(_ condition: @autoclosure () throws -> Bool, line: Int = #line) throws {
    if try !condition() { fatalError("Store test failed at line \(line)") }
}

func rejects(_ body: () throws -> Void, line: Int = #line) {
    do { try body() } catch { return }
    fatalError("Expected an error at line \(line)")
}

let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: dir) }
let url = dir.appendingPathComponent("Library.sqlite")

do {
    let app = try Store(url: url)
    let host = try Store(url: url)
    let project = try app.addFolder(" Project ", parent: nil)
    let chapter = try app.addFolder("Chapter", parent: project)
    let reading = try app.addFolder("Reading", parent: nil)
    rejects { _ = try app.addFolder("project", parent: nil) }
    rejects { _ = try app.addFolder(" ", parent: nil) }
    rejects { _ = try app.addFolder("No parent", parent: 999) }
    try app.renameFolder(project, name: "Manuscript")
    try check(app.folders().contains(Folder(id: chapter, name: "Chapter", parent: project)))

    let draft = Paper(title: "A {Q}uantum State", authors: ["García, Jane", "Alan Smith"],
                      abstract: "We study ψ.", year: "2019", doi: "10.48550/arXiv.1901.10000v1",
                      url: "https://arxiv.org/abs/1901.10000v1", type: "misc", key: "Custom",
                      notes: "For §2.\n√", extra: ["primaryclass": "cond-mat"])
    let added = try app.ingest([draft], folder: chapter)[0]
    try check(added.action == "added")
    try check(app.consumeCapture() == nil)
    let id = added.id
    try app.setMembership([id], folder: reading, included: true)
    try check(app.memberships()[id] == [chapter, reading])
    let brief = try app.papers()[0]
    try check(brief.abstract.isEmpty && brief.notes.isEmpty && brief.extra.isEmpty)
    try check(brief.doi.isEmpty && brief.arxiv == "1901.10000" && brief.type == "article")
    try check(app.paper(id)?.notes == draft.notes)
    try check(app.paper(id)?.extra == draft.extra)

    // No shared ID yet: identify the published paper by title + author.
    let published = Paper(title: "A quantum state", authors: ["J. Garcia", "A. Smith"],
                          journal: "Phys. Rev. B", year: "2021", volume: "103",
                          number: "2", pages: "020001", doi: "https://doi.org/10.1103/PhysRevB.103.020001",
                          url: "https://journals.aps.org/prb/abstract/10.1103/PhysRevB.103.020001",
                          publisher: "APS", month: "1")
    var fullName = published
    fullName.journal = "Physical Review B"
    let result = try host.ingest([fullName], capture: true)[0]
    try check(result.action == "updated" && result.id == id)
    try check(app.consumeCapture() == id)
    try check(app.consumeCapture() == nil)
    var saved = try app.paper(id)!
    try check(saved.id == id && saved.journal == published.journal && saved.type == "article")
    try check(saved.year == "2021" && saved.month == "1" && saved.url == published.url)
    try check(saved.doi == "10.1103/PhysRevB.103.020001" && saved.arxiv == brief.arxiv)
    try check(saved.key == "Custom" && saved.abstract == draft.abstract && saved.notes == draft.notes)
    try check(saved.authors == draft.authors && saved.title == draft.title)
    try check(app.ingest([draft])[0].action == "unchanged")
    try check(app.ingest([published])[0].action == "unchanged")

    saved.title = "Manually edited title"
    try app.update(saved)
    try app.updateNotes(id, notes: "Notes' ©\u{0} and new lines.\n")
    let secondVersion = Paper(title: "Changed", arxiv: "https://arxiv.org/pdf/1901.10000v3.pdf?download=1")
    try check(host.ingest([secondVersion], capture: true)[0].action == "unchanged")
    try check(app.consumeCapture() == id)
    let byDOI = Paper(title: "Changed", doi: "doi: 10.1103/physrevb.103.020001", extra: ["issn": "1234"])
    try check(host.ingest([byDOI])[0].action == "updated")
    try check(app.paper(id)?.title == saved.title)
    try check(app.paper(id)?.notes == "Notes' ©\u{0} and new lines.\n")
    try check(app.paper(id)?.extra == ["primaryclass": "cond-mat", "issn": "1234"])

    let diffDOI = Paper(title: saved.title, authors: saved.authors, doi: "10.1103/different")
    let diffAuthor = Paper(title: saved.title, authors: ["L. Wang"])
    let addedIDs = try app.ingest([diffDOI, diffAuthor], folder: reading).map(\.id)
    try check(app.papers().map(\.id) == [addedIDs[1], addedIDs[0], id])
    saved.doi = diffDOI.doi
    rejects { try app.update(saved) }
    try check(app.paper(id)?.doi != diffDOI.doi)
    rejects { _ = try app.ingest([Paper(title: "Should roll back"), Paper()]) }
    try check(app.papers().count == 3)
    try app.setMembership(addedIDs, folder: reading, included: false)
    try check(app.memberships() == [id: [chapter, reading]])
    rejects { try app.setMembership([id, 999], folder: project, included: true) }
    try check(app.memberships() == [id: [chapter, reading]])
    try app.deleteFolder(project)
    try check(app.folders() == [Folder(id: reading, name: "Reading", parent: nil)])
    try check(app.memberships() == [id: [reading]])
    try check(app.papers().count == 3)
    try app.delete(addedIDs)

    // A later complete record links previously unrelated versions.
    let a = Paper(title: "Earlier title", authors: ["T. Lee"], arxiv: "arXiv:cond-mat/0012345v2",
                  month: "10", notes: "Draft note")
    let b = Paper(title: "Later title", authors: ["Lee, T.", "P. Kaur"], journal: "PRX",
                  doi: "10.1103/PRX.1", notes: "Published note")
    let first = try app.ingest([a], folder: reading)[0].id
    let another = try app.addFolder("More", parent: nil)
    _ = try app.ingest([b], folder: another)
    let merged = try host.ingest([Paper(title: b.title, doi: b.doi, arxiv: "cond-mat/0012345")])[0]
    try check(merged.id == first && merged.action == "updated")
    try check(app.paper(first)?.notes == "Draft note\n\nPublished note")
    try check(app.ingest([a])[0].action == "unchanged")
    try check(app.paper(first)?.month == "")
    try check(app.paper(first)?.authors == ["T. Lee", "P. Kaur"])
    try check(app.memberships()[first] == [reading, another])
    try check(app.papers().count == 2)
    try app.delete([first])
    try check(app.memberships() == [id: [reading]])
}
// A verified match can change the title, reorder people, or remove a coauthor.
do {
    let db = try Store(url: dir.appendingPathComponent("Publication.sqlite"))
    let folder = try db.addFolder("Manuscript", parent: nil)
    let draft = Paper(title: "Early title", authors: ["Lee, Ada", "Wu, Tim"], abstract: "Draft abstract",
                      year: "2025", arxiv: "2504.12345", month: "04", key: "MyKey", notes: "Local note")
    let id = try db.ingest([draft], folder: folder)[0].id
    let original = try db.papers()[0]
    var publication = Paper(title: "Final title", authors: ["Lee, Ada"], journal: "Physical Review B",
                            year: "2026", doi: "10.1103/example", arxiv: draft.arxiv, month: "6")
    try check(db.applyPublication(publication, to: original) == id)
    try check(db.ingest([draft])[0].action == "unchanged")
    let saved = try db.paper(id)!
    try check(saved.title == "Final title" && saved.authors == ["Lee, Ada"] && saved.dateLabel == "Jun 2026")
    try check(saved.key == "MyKey" && saved.notes == draft.notes && saved.abstract == draft.abstract)
    try check(db.memberships()[id] == [folder] && db.papers().count == 1)
    publication.title = "Corrected title"
    publication.authors = ["Wu, Tim", "Lee, Ada"]
    try check(db.applyPublication(publication, to: saved) == id)
    try check(db.paper(id)?.authors == publication.authors && db.paper(id)?.title == publication.title)
    var manual = try db.paper(id)!
    let pending = manual
    manual.authors = ["Corrected, Alex"]
    try db.update(manual)
    try check(db.applyPublication(publication, to: pending) == nil && db.paper(id) == manual)
    publication.doi = "10.1103/wrong"
    try check(db.applyPublication(publication, to: manual) == nil && db.paper(id) == manual)
}
// A deleted or edited preprint cannot be replaced by a late search result.
do {
    let db = try Store(url: dir.appendingPathComponent("Lookup.sqlite"))
    let draft = Paper(title: "Title", authors: ["A. Lee"], arxiv: "2602.12345", key: "keep")
    let publication = Paper(title: "Title", authors: draft.authors, journal: "Physical Review Letters",
                            year: "2026", doi: "10.1103/sample", arxiv: draft.arxiv)
    let id = try db.ingest([draft])[0].id
    let original = try db.paper(id)!
    var edited = original
    edited.title = "Edited title"
    try db.update(edited)
    try check(db.applyPublication(publication, to: original) == nil)
    try check(db.paper(id) == edited)
    try db.delete([id])
    try check(db.applyPublication(publication, to: edited) == nil && db.papers().isEmpty)
    let newer = try db.ingest([draft])[0].id
    try check(db.applyPublication(publication, to: original) == nil)
    try check(db.paper(newer)?.isPreprint == true)
}
let reopened = try Store(url: url)
try check(reopened.papers().map(\.title) == ["Manually edited title"])

// Simultaneous native hosts opening a fresh library must serialize their imports.
let fresh = dir.appendingPathComponent("Concurrent.sqlite")
DispatchQueue.concurrentPerform(iterations: 5) { n in
    do {
        let connection = try Store(url: fresh)
        _ = try connection.ingest([Paper(title: "Paper", doi: "10.1103/Test", notes: "Note \(n)")])
    } catch { fatalError(error.localizedDescription) }
}
let concurrent = try Store(url: fresh)
try check(concurrent.papers().count == 1)
try check(concurrent.paper(1)?.notes.split(separator: "\n").count == 5)
print("Store tests passed")
