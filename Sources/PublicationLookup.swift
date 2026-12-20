import Foundation

// The importer queues batches. Each request is awaited before the next one
// starts, so feedback is incremental and a large library never fans out.
struct PublicationLookup {
    typealias Fetch = (URLRequest) async throws -> Data
    private let fetch: Fetch

    init(fetch: @escaping Fetch = { try await Service.shared.load($0) }) {
        self.fetch = fetch
    }

    func check(_ papers: [Paper], onResult: @escaping (Paper, Result<Paper?, Error>) async -> Void) async {
        let size = 40
        for start in stride(from: 0, to: papers.count, by: size) {
            guard !Task.isCancelled else { return }
            let chunk = papers[start...].prefix(size)
            let ids = chunk.filter { $0.isPreprint && Self.doi($0.doi) == nil }.compactMap { Paper.arxivID($0.arxiv) }
            // If arXiv is unavailable, Crossref can still match by title and first author.
            let links = ids.isEmpty ? [:] : (try? await arxivLinks(ids)) ?? [:]
            for paper in chunk {
                guard !Task.isCancelled else { return }
                // A manual recheck can also refresh an existing arXiv + journal
                // pair. Never rematch an existing publication by title.
                let known = Self.doi(paper.doi)
                guard paper.isPreprint || known != nil, let id = Paper.arxivID(paper.arxiv) else {
                    await onResult(paper, .success(nil))
                    continue
                }
                let doi = known ?? links[id]
                let result: Result<Paper?, Error>
                do { result = .success(try await crossref(paper, doi: doi)) }
                catch { result = .failure(error) }
                guard !Task.isCancelled else { return }
                await onResult(paper, result)
            }
        }
    }

    private static func doi(_ text: String) -> String? {
        let id = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"(?i)^(?:doi:\s*|https?://(?:dx\.)?doi\.org/)"#, with: "", options: .regularExpression)
        guard !id.lowercased().hasPrefix("10.48550/arxiv."), !id.contains("/../"),
              id.range(of: #"^10\.[0-9]{4,9}/[^\s?#<>"]{1,512}\z"#, options: .regularExpression) != nil else { return nil }
        return id
    }

    private func arxivLinks(_ ids: [String]) async throws -> [String: String] {
        // arXiv's Atom feed may arrive out of order. Match the versioned entry ID.
        let endpoint = "https://export.arxiv.org/api/query?id_list=" + ids.joined(separator: ",") + "&max_results=\(ids.count)"
        let data = try await fetch(URLRequest(url: URL(string: endpoint)!))
        let feed = try XMLDocument(data: data, options: .nodeLoadExternalEntitiesNever)
        var links: [String: String] = [:]
        for entry in feed.rootElement()?.children ?? [] where entry.localName == "entry" {
            func field(_ name: String) -> String? {
                entry.children?.first { $0.localName == name }?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard let link = field("id"), let path = URL(string: link)?.path, path.hasPrefix("/abs/"),
                  let id = Paper.arxivID(String(path.dropFirst(5))), let doi = field("doi") else { continue }
            links[id] = Self.doi(doi)
        }
        return links
    }

    private typealias Object = [String: Any]

    private func crossref(_ paper: Paper, doi: String?) async throws -> Paper? {
        var endpoint = URLComponents(string: "https://api.crossref.org/works")!
        let surname = AuthorNames.surname(paper.authors.first ?? "")
        if let doi {
            endpoint.path += "/" + doi
        } else {
            guard Self.normalized(paper.title).count >= 10, !Self.normalized(surname).isEmpty else { return nil }
            let query = paper.title.filter { !"{}$".contains($0) }.prefix(300) + " " + surname.prefix(60)
            endpoint.queryItems = [URLQueryItem(name: "query.bibliographic", value: String(query)),
                                   URLQueryItem(name: "filter", value: "type:journal-article"),
                                   URLQueryItem(name: "rows", value: "3")]
            endpoint.percentEncodedQuery = endpoint.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = endpoint.url else { throw URLError(.badURL) }
        let data = try await fetch(URLRequest(url: url))
        guard let root = try JSONSerialization.jsonObject(with: data) as? Object,
              let message = root["message"] as? Object else { throw URLError(.cannotParseResponse) }
        let items = doi != nil ? [message] : (message["items"] as? [Object] ?? [])
        var matches: [Paper] = []
        for item in items {
            guard item["type"] as? String == "journal-article",
                  let published = Self.doi(item["DOI"] as? String ?? ""),
                  let journal = (item["container-title"] as? [String])?.first, !journal.isEmpty else { continue }
            if let doi {
                guard doi.caseInsensitiveCompare(published) == .orderedSame else { continue }
            } else {
                guard let title = (item["title"] as? [String])?.first,
                      let family = (item["author"] as? [Object])?.first?["family"] as? String,
                      Self.normalized(title) == Self.normalized(paper.title),
                      Self.normalized(family) == Self.normalized(surname) else { continue }
            }
            let dates = ["published-print", "published", "issued", "published-online"].compactMap { field in
                ((item[field] as? Object)?["date-parts"] as? [[Int]])?.first
            }
            let year = dates.compactMap(\.first).first
            let month = dates.first { $0.first == year && $0.count > 1 && (1...12).contains($0[1]) }?[1]
            func value(_ field: String) -> String { item[field] as? String ?? "" }
            let article = value("article-number")
            matches.append(Paper(title: Self.publishedTitle(item, preserving: paper.title),
                                 authors: Self.publishedAuthors(item, preserving: paper.authors), journal: journal,
                                 year: year.map(String.init) ?? "", volume: value("volume"), number: value("issue"),
                                 pages: article.isEmpty ? value("page") : article, doi: doi ?? published,
                                 url: "https://doi.org/" + (doi ?? published), arxiv: paper.arxiv,
                                 publisher: value("publisher"), month: month.map(String.init) ?? ""))
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private static func publishedTitle(_ item: Object, preserving original: String) -> String {
        guard let raw = (item["title"] as? [String])?.first else { return original }
        let title = raw
            .replacingOccurrences(of: #"(?i)</?(?:jats:)?(?:i|b|em|italic|bold|strong|span)\b[^>]*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<(?:jats:)?sub>([^<>]+)</(?:jats:)?sub>"#, with: #"\$_{$1}\$"#, options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<(?:jats:)?sup>([^<>]+)</(?:jats:)?sup>"#, with: #"\$^{$1}\$"#, options: .regularExpression)
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'").replacingOccurrences(of: "&nbsp;", with: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: " :", with: ":").replacingOccurrences(of: " ,", with: ",")
        // Avoid flattening MathML or replacing a hand-formatted TeX title
        // with another spelling of the same text.
        guard !normalized(title).isEmpty, title.range(of: #"</?[a-zA-Z][^>]*>"#, options: .regularExpression) == nil else {
            return original
        }
        if original.contains(where: { "{}$\\".contains($0) }), normalized(title) == normalized(original) {
            return original
        }
        return title
    }

    private static func publishedAuthors(_ item: Object, preserving original: [String]) -> [String] {
        guard let authors = item["author"] as? [Object], !authors.isEmpty else { return original }
        let existing = Dictionary(grouping: original) { normalized(AuthorNames.short($0)) }
        var names: [String] = []
        for author in authors {
            func field(_ key: String) -> String {
                (author[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let family = field("family"), given = field("given"), group = field("name")
            let name: String
            if !group.isEmpty {
                name = "{\(group)}"
            } else {
                // Never silently discard one contributor from a partial byline.
                guard !family.isEmpty, !given.isEmpty else { return original }
                name = [family, field("suffix"), given].filter { !$0.isEmpty }.joined(separator: ", ")
            }
            let primary = normalized(group.isEmpty ? family : group)
            guard !primary.isEmpty, !["etal", "others", "unknown"].contains(primary) else { return original }
            let key = normalized(AuthorNames.short(name))
            let full = AuthorNames.full(name)
            // Preserve full given names if Crossref has only initials, even
            // when the journal reorders the authors or adds a coauthor.
            if let prior = existing[key], prior.count == 1,
               AuthorNames.full(prior[0]) == full || normalized(full) == key {
                names.append(prior[0])
            } else {
                names.append(name)
            }
        }
        return names
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: #"</?[a-zA-Z][^>]*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber || "+=−/".contains($0) }
    }

    // No background timers. Sleep only when a subsequent request would exceed
    // arXiv's 3 s interval or Crossref's public DOI (5/s) and query (1/s) limits.
    private actor Service {
        static let shared = Service()
        private var next = [String: ContinuousClock.Instant]()
        private let session = URLSession(configuration: .ephemeral)

        func load(_ request: URLRequest) async throws -> Data {
            guard let url = request.url, let host = url.host else { throw URLError(.badURL) }
            if let time = next[host] { try await Task.sleep(until: time, clock: .continuous) }
            try Task.checkCancellation()
            let delay: Duration = host == "export.arxiv.org" ? .seconds(3)
                : (url.query == nil ? .milliseconds(210) : .milliseconds(1050))
            next[host] = .now + delay
            var request = request
            request.timeoutInterval = 2.8
            request.setValue("Lattice/1.3 (macOS citation manager)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if http.statusCode == 429 {
                let wait = Int(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 10
                next[host] = .now + .seconds(max(10, min(120, wait)))
            }
            guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
            return data
        }
    }
}
