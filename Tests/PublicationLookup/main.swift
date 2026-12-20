import Foundation

let publicPaper = Paper(title: "Colloquium: Topological insulators", authors: ["M. Z. Hasan", "C. L. Kane"],
                        year: "2010", arxiv: "1002.3895")
let apsDOI = "10.1103/RevModPhys.82.3045"
if CommandLine.arguments.contains("--live") {
    var stale = publicPaper
    stale.title = "Topological insulators"
    stale.authors = ["C. L. Kane"]
    stale.doi = apsDOI
    stale.journal = "Rev. Mod. Phys."
    await PublicationLookup().check([publicPaper, stale]) { source, result in
        if case let .success(paper?) = result, paper.doi.lowercased() == apsDOI.lowercased() {
            print("Live match:", paper.doi, paper.title, paper.authors, paper.dateLabel)
            if source.published {
                precondition(paper.title == publicPaper.title && paper.dateLabel == "Nov 2010")
                precondition(paper.authors.map(AuthorNames.surname) == ["Hasan", "Kane"])
            }
        } else {
            print("Live check unavailable:", result)
            exit(1)
        }
    }
    exit(0)
}

let atom = Data("""
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:arxiv="http://arxiv.org/schemas/atom">
  <entry><id>https://arxiv.org/abs/cond-mat/9901001v3</id></entry>
  <entry><id>http://arxiv.org/abs/1002.3895v2</id><arxiv:doi>\(apsDOI)</arxiv:doi></entry>
</feed>
""".utf8)
let journal = """
"type":"journal-article","container-title":["Reviews of Modern Physics"],
"volume":"82","issue":"4","page":"3045-3067","published-print":{"date-parts":[[2010,11]]},
"issued":{"date-parts":[[2009,1]]},"publisher":"APS"
"""
func byDOI(_ doi: String, metadata: String = #"""
"title":["A revised title"],
"author":[{"given":"C.","family":"Kane"},{"given":"M. Z.","family":"Hasan"},{"given":"Ada","family":"de la Cruz"}]
"""#) -> Data {
    Data("""
    {"message":{"DOI":"\(doi)",\(metadata),\(journal)}}
    """.utf8)
}
func search(_ author: String, title: String = "A Study of <i>Topological</i> States", count: Int = 1) -> Data {
    let record = """
    {"DOI":"10.1234/article.1234","title":["\(title)"],"author":[{"family":"\(author)"}],"article-number":"0123",\(journal)}
    """
    return Data(#"{"message":{"items":["#.utf8) + Data(Array(repeating: record, count: count).joined(separator: ",").utf8) + Data("]}}".utf8)
}
let draft = Paper(title: "A Study of {Topological} States", authors: ["García, Alice", "B. NeverSend"],
                  abstract: "NeverSend", arxiv: "cond-mat/9901001", notes: "NeverSend")
let known = Paper(title: "A paper", doi: "10.1234/example", arxiv: "2101.00001")
let invalid = Paper(title: "Private metadata", arxiv: "https://example.net/other")
let published = Paper(title: "Published already", journal: "Physics", arxiv: "2102.00001")
var requests = [URL]()
let client = PublicationLookup { request in
    let url = request.url!
    requests.append(url)
    precondition(url.scheme == "https" && !url.absoluteString.contains("NeverSend"))
    if url.host == "export.arxiv.org" {
        precondition(url.query == "id_list=1002.3895,cond-mat/9901001&max_results=2")
        return atom
    }
    precondition(url.host == "api.crossref.org")
    if url.query != nil {
        precondition(url.query!.contains("type:journal-article"))
        return search("Garcia")
    }
    if url.path == "/works/" + apsDOI { return byDOI(apsDOI.lowercased()) }
    precondition(url.path == "/works/" + known.doi)
    return byDOI(known.doi)
}
var results = [String: Paper]()
var checked = 0
await client.check([publicPaper, draft, known, invalid, published]) { source, result in
    checked += 1
    results[source.arxiv] = try! result.get()
}
precondition(checked == 5 && requests.count == 4 && results.count == 3)
let aps = results[publicPaper.arxiv]!
precondition(aps.doi == apsDOI && aps.title == "A revised title" && aps.year == "2010" && aps.month == "11")
precondition(aps.authors == ["Kane, C.", "M. Z. Hasan", "de la Cruz, Ada"])
precondition(aps.volume == "82" && aps.pages == "3045-3067" && aps.number == "4" && aps.publisher == "APS")
precondition(aps.url == "https://doi.org/" + apsDOI)
precondition(results[draft.arxiv]?.pages == "0123" && results[draft.arxiv]?.notes == "")
precondition(results[draft.arxiv]?.title == draft.title && results[draft.arxiv]?.authors == draft.authors)

// Explicit rechecks can repair earlier imports with the journal DOI already saved.
let recheck = Paper(title: #"A {Hall} state in $X_{2}$"#, authors: ["Lee, Marie", "T. Doe"],
                    journal: "Rev. Mod. Phys.", doi: apsDOI, arxiv: publicPaper.arxiv)
func refresh(_ metadata: String, source: Paper = recheck) async -> Paper {
    var refreshed: Paper?
    await PublicationLookup { request in
        precondition(request.url?.absoluteString == "https://api.crossref.org/works/" + apsDOI)
        return byDOI(apsDOI, metadata: metadata)
    }.check([source]) { _, result in refreshed = try! result.get() }
    return refreshed!
}
let changed = await refresh(#"""
"title":["New <i>spin</i> &amp; charge modes in X<sub>2</sub>"],
"author":[{"given":"Taylor","family":"Doe","suffix":"Jr."},{"given":"M.","family":"Lee"},{"name":"The Physics and Materials Team"}]
"""#)
precondition(changed.title == #"New spin & charge modes in X$_{2}$"#)
precondition(changed.authors == ["Doe, Jr., Taylor", "Lee, Marie", "{The Physics and Materials Team}"])
let shorter = await refresh(#""author":[{"given":"Taylor","family":"Doe"}]"#)
precondition(shorter.title == recheck.title && shorter.authors == ["Doe, Taylor"])
let revised = await refresh(#""title":["A new title"]"#)
precondition(revised.title == "A new title" && revised.authors == recheck.authors)
let colloquium = await refresh(#""title":["<i>Colloquium</i>\n   : Topological insulators"]"#)
precondition(colloquium.title == publicPaper.title)
var plain = recheck
plain.title = "Many body physics"
for title in ["Many-Body Physics", "Many body physics?", "Many Body Physics"] {
    let result = await refresh("\"title\":[\"\(title)\"]", source: plain)
    precondition(result.title == title)
}
for metadata in [
    #""title":["A Hall state in X<sub>2</sub>"],"author":[{"family":"Lee"}]"#,
    #""title":["A <mml:math><mml:mi>x</mml:mi></mml:math> state"],"author":[]"#,
    #""title":[" "],"author":[{"family":"Other","given":"Q."},{"name":"et al."}]"#,
    #""title":[],"author":[{"family":"Other","given":"Q."},{"given":"No Last Name"}]"#
] {
    let unchanged = await refresh(metadata)
    precondition(unchanged.title == recheck.title && unchanged.authors == recheck.authors)
}
let dates = Data(#"""
{"message":{"DOI":"10.1234/example","type":"journal-article","container-title":["Journal"],
"published-print":{"date-parts":[[2025]]},"published":{"date-parts":[[2024,12]]},"issued":{"date-parts":[[2025,1]]}}}
"""#.utf8)
await PublicationLookup { _ in dates }.check([known]) { _, result in
    let p = try! result.get()
    precondition(p?.year == "2025" && p?.month == "1")
}
for data in [search("Other"), search("Garcia", title: "A different title"), search("Garcia", count: 2)] {
    let failedArxiv = PublicationLookup { request in
        if request.url?.host == "export.arxiv.org" { throw URLError(.timedOut) }
        return data
    }
    await failedArxiv.check([draft]) { _, result in
        guard case .success(nil) = result else { fatalError("Ambiguous result was accepted") }
    }
}
await PublicationLookup { _ in byDOI("10.1234/wrong") }.check([known]) { _, result in
    guard case .success(nil) = result else { fatalError("Contradictory DOI was accepted") }
}
await PublicationLookup { _ in throw URLError(.timedOut) }.check([draft]) { _, result in
    guard case .failure = result else { fatalError("Timeout lost") }
}
let cancelled = Task {
    let slow = PublicationLookup { _ in
        try await Task.sleep(for: .seconds(10))
        return atom
    }
    await slow.check([draft]) { _, _ in fatalError("Cancelled checks cannot update the UI") }
}
cancelled.cancel()
await cancelled.value
print("Publication lookup tests passed")
