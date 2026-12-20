import Foundation

struct Paper: Codable, Equatable {
    var id: Int64 = 0
    var title = ""
    var authors: [String] = []
    var abstract = ""
    var journal = ""
    var year = ""
    var volume = ""
    var number = ""
    var pages = ""
    var doi = ""
    var url = ""
    var arxiv = ""
    var publisher = ""
    var month = ""
    var type = "article"
    var key = ""
    var notes = ""
    var extra: [String: String] = [:]
}

extension Paper {
    static func webURL(_ value: String) -> URL? {
        guard let u = URL(string: value), let scheme = u.scheme?.lowercased(),
              ["http", "https"].contains(scheme), u.host?.isEmpty == false else { return nil }
        return u
    }
    var preprintLink: URL? {
        if !arxiv.isEmpty { return Self.webURL("https://arxiv.org/abs/" + arxiv) }
        if let link = Self.webURL(url), let host = link.host?.lowercased(),
           host == "arxiv.org" || host.hasSuffix(".arxiv.org") { return link }
        return nil
    }
    var primaryLink: URL? {
        if doi.hasPrefix("10."), let path = doi.addingPercentEncoding(withAllowedCharacters:
            .urlPathAllowed.subtracting(CharacterSet(charactersIn: "?#%"))),
           let link = Self.webURL("https://doi.org/" + path) { return link }
        return Self.webURL(url) ?? preprintLink
    }

    var published: Bool {
        !journal.isEmpty && !journal.lowercased().hasPrefix("arxiv") && journal.lowercased() != "corr"
    }
    var isPreprint: Bool { !arxiv.isEmpty && !published }
    var canCheckPublication: Bool { isPreprint || (!arxiv.isEmpty && !doi.isEmpty) }

    // The same ID is used for arXiv requests and the preprint date fallback.
    private static let idPattern = try! NSRegularExpression(
        pattern: #"^([0-9]{4}\.[0-9]{4,5}|[a-z][a-z.-]{0,30}/[0-9]{7})(?:v[0-9]+)?\z"#)

    static func arxivID(_ text: String) -> String? {
        let id = text.lowercased()
        guard let match = idPattern.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)),
              let range = Range(match.range(at: 1), in: id) else { return nil }
        return String(id[range])
    }

    private static let months = ["January", "February", "March", "April", "May", "June",
                                 "July", "August", "September", "October", "November", "December"]
    private static let monthNames: [String: Int] = {
        var names = ["sept": 9]
        for (index, name) in months.enumerated() {
            names[name.lowercased()] = index + 1
            names[name.prefix(3).lowercased()] = index + 1
        }
        return names
    }()

    // Only use the arXiv announcement month for an undated preprint. Never
    // present it as the publication month or write it back into the BibTeX.
    var publicationDate: (year: String, month: Int) {
        let raw = month.trimmingCharacters(in: CharacterSet(charactersIn: "{}. \t\n"))
        let number = Int(raw) ?? Self.monthNames[raw.lowercased()] ?? 0
        let known = (1...12).contains(number) ? number : 0
        if isPreprint, raw.isEmpty || year.isEmpty, let id = Self.arxivID(arxiv),
           let digits = id.split(separator: "/").last,
           let yy = Int(digits.prefix(2)), let mm = Int(digits.dropFirst(2).prefix(2)), (1...12).contains(mm) {
            let submitted = String((id.contains("/") && yy >= 91 ? 1900 : 2000) + yy)
            if year.isEmpty || submitted == year { return (submitted, raw.isEmpty ? mm : known) }
        }
        return (year, known)
    }

    var dateLabel: String {
        let date = publicationDate
        guard date.month > 0, !date.year.isEmpty else { return date.year }
        return "\(Self.months[date.month - 1].prefix(3)) \(date.year)"
    }

    // Also accept references saved as "journal = {arXiv:...}" without an eprint.
    var journalArxivID: String {
        guard journal.lowercased().hasPrefix("arxiv"),
              let range = journal.range(of: #"(?i)(?:[a-z.-]+/\d{7}|\d{4}\.\d{4,5})(?=v\d+\b|\b)"#,
                                        options: .regularExpression) else { return "" }
        return String(journal[range])
    }
}
