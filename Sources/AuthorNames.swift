import Foundation

// Keep the original metadata intact. Only the list, byline and preprint export
// need alternate forms of an author's name.
enum AuthorNames {
    private static let particles: Set<String> = [
        "al", "bin", "da", "das", "de", "del", "della", "den", "der", "di", "do",
        "dos", "du", "el", "la", "le", "st.", "ten", "ter", "van", "von", "zu", "zur"
    ]
    private static let suffixes: Set<String> = ["jr", "jr.", "sr", "sr.", "ii", "iii", "iv"]

    // BibTeX protects literal organizations and multiword surnames with braces.
    private static func split(_ text: String, commas: Bool = false) -> [String] {
        var depth = 0
        return text.split { c in
            if c == "{" { depth += 1 }
            if c == "}" { depth = max(0, depth - 1) }
            return depth == 0 && (commas ? c == "," : c.isWhitespace || c == "~")
        }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private struct Name {
        var given = ""
        var family = ""
        var suffix = ""

        init(_ raw: String) {
            var parts = split(raw, commas: true)
            guard let first = parts.first else { return }
            if parts.count > 1, let last = parts.last, suffixes.contains(last.lowercased()) {
                suffix = parts.removeLast()
            }
            if parts.count >= 2 {
                family = first
                if parts.count > 2 { suffix = parts[1] }
                given = parts.last!
                return
            }
            var words = split(first)
            if let last = words.last, ["collaboration", "consortium", "team", "group"].contains(last.lowercased()) {
                family = "{\(first)}"
                return
            }
            if words.count > 2 && suffixes.contains(words.last!.lowercased()) { suffix = words.removeLast() }
            var start = max(0, words.count - 1)
            while start > 1 && particles.contains(words[start-1].lowercased()) { start -= 1 }
            family = words[start...].joined(separator: " ")
            given = words[..<start].joined(separator: " ")
        }

        func display(short: Bool) -> String {
            let first = short ? initials(plain(given)) : plain(given)
            return [first, plain(family), plain(suffix)].filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    // Normalize common TeX accents for display without altering the exported spelling.
    private static func plain(_ text: String) -> String {
        var result = text
        if result.contains("\\") {
            result = result.replacingOccurrences(of: #"\&"#, with: "&")
            for (accent, mark) in accents where result.contains("\\" + String(accent)) {
                let command = NSRegularExpression.escapedPattern(for: "\\" + String(accent))
                result = result.replacingOccurrences(of: command + #"\s*\{?(\p{L})\}?"#,
                    with: "$1" + mark, options: .regularExpression)
            }
        }
        if result.contains("{") { result.removeAll { $0 == "{" || $0 == "}" } }
        return result.contains("~") ? result.replacingOccurrences(of: "~", with: " ") : result
    }
    private static let accents: [Character: String] = [
        "'":"\u{301}", "`":"\u{300}", "\"":"\u{308}", "^":"\u{302}", "~":"\u{303}", "v":"\u{30c}", "c":"\u{327}"
    ]

    private static func initials(_ given: String) -> String {
        given.split(whereSeparator: \.isWhitespace).map { word in
            word.split(whereSeparator: { "-‐‑".contains($0) }).map { part in
                part.split(separator: ".").map { piece in
                    let compact = (2...3).contains(piece.count) && piece.allSatisfy(\.isUppercase)
                    return piece.prefix(compact ? piece.count : 1).map { $0.uppercased() + "." }.joined(separator: " ")
                }.joined(separator: " ")
            }.joined(separator: "-")
        }.joined(separator: " ")
    }

    static func surname(_ raw: String) -> String { plain(Name(raw).family) }
    static func short(_ raw: String) -> String { Name(raw).display(short: true) }
    static func full(_ raw: String) -> String { Name(raw).display(short: false) }

    static func bib(_ raw: String) -> String {
        let name = Name(raw)
        return [name.family, name.suffix, name.given].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func byline(_ authors: [String], limit: Int) -> String {
        var names = authors.prefix(max(1, limit)).map(full)
        if let last = names.last, ["others", "et al.", "et al"].contains(last.lowercased()) { names.removeLast() }
        if names.isEmpty { return "" }
        if names.count < authors.count { return names.joined(separator: ", ") + " et al." }
        let last = names.removeLast()
        if names.isEmpty { return last }
        return names.joined(separator: ", ") + (names.count == 1 ? " and " : ", and ") + last
    }
}
