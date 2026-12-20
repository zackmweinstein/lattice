import Foundation

struct BibOptions: Codable {
    static let availableFields = [
        "author", "title", "journal", "year", "volume", "number", "pages", "month",
        "publisher", "doi", "url", "eprint", "archiveprefix", "abstract", "note", "extra"
    ]
    static let tokens = ["{author}", "{year}", "{title}", "{journal}", "{authors}"]
    var fields: Set<String> = [
        "author", "title", "journal", "year", "volume", "number", "pages", "doi",
        "eprint", "archiveprefix", "extra"
    ]
    var pattern = "{author}{year}{title}"
    var useOriginalKeys = true
    // Optional for compatibility with settings saved before the preprint format.
    var preprintURL: Bool?
}

enum BibTeX {
    // Reserve explicit keys first, then allocate in insertion order. Filtering or sorting
    // the UI should never change which paper gets an "a" or "b" suffix.
    static func keys(for papers: [Paper], options: BibOptions) -> [Int64: String] {
        let ordered = papers.sorted { $0.id < $1.id }
        var keys: [Int64: String] = [:]
        var used: Set<String> = []
        if options.useOriginalKeys {
            for p in ordered {
                let key = cleanKey(p.key)
                if !key.isEmpty && used.insert(key.lowercased()).inserted { keys[p.id] = key }
            }
        }
        var suffixes: [String: Int] = [:]
        for p in ordered where keys[p.id] == nil {
            let original = options.useOriginalKeys ? cleanKey(p.key) : ""
            let base = original.isEmpty ? generatedKey(p, pattern: options.pattern) : original
            var key = base
            let stem = base.lowercased()
            while !used.insert(key.lowercased()).inserted {
                var n = suffixes[stem, default: 0]
                suffixes[stem] = n + 1
                var suffix = ""
                repeat {
                    suffix = String(UnicodeScalar(97 + n % 26)!) + suffix
                    n = n / 26 - 1
                } while n >= 0
                key = base + suffix
            }
            keys[p.id] = key
        }
        return keys
    }

    private static func cleanKey(_ s: String) -> String {
        s.filter { $0.isASCII && ($0.isLetter || $0.isNumber || "._:+/-@".contains($0)) }
    }

    private static let filler: Set<String> = ["a", "an", "the", "of", "and", "on", "in", "for", "to", "with"]
    private static func word(_ s: String) -> String {
        if s.utf8.allSatisfy({ $0 < 128 }) { return s.filter { $0.isLetter || $0.isNumber } }
        let latin = s.applyingTransform(.toLatin, reverse: false) ?? s
        return latin.folding(options: .diacriticInsensitive, locale: nil)
            .filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    private static func surname(_ author: String) -> String {
        if author.first == "{" && author.last == "}" { return word(author) }
        if let comma = author.firstIndex(of: ",") { return word(String(author[..<comma])) }
        return word(String(author.split(whereSeparator: { $0.isWhitespace || $0 == "~" }).last ?? ""))
    }

    private static func generatedKey(_ p: Paper, pattern: String) -> String {
        var result = pattern
        if result.contains("{author}") {
            let name = surname(p.authors.first ?? "")
            result = result.replacingOccurrences(of: "{author}", with: name.isEmpty ? "Anon" : name)
        }
        if result.contains("{authors}") {
            let initials = p.authors.compactMap { surname($0).first }
            result = result.replacingOccurrences(of: "{authors}", with: String(initials).uppercased())
        }
        if result.contains("{title}") {
            var prose = p.title
            if prose.contains("$") || prose.contains("\\") {
                prose = prose.replacingOccurrences(of: #"\$[^$]*\$|\\\(.*?\\\)|\\[a-zA-Z]+"#,
                                                   with: " ", options: .regularExpression)
            }
            let words = prose.split(whereSeparator: \.isWhitespace).lazy.map { word(String($0)) }
            let title = words.first { !$0.isEmpty && !filler.contains($0.lowercased()) } ?? ""
            result = result.replacingOccurrences(of: "{title}", with: title.prefix(1).uppercased() + title.dropFirst())
        }
        if result.contains("{journal}") {
            let initials = p.journal.split(whereSeparator: \.isWhitespace)
                .filter { !filler.contains($0.lowercased()) }.compactMap { word(String($0)).first }
            result = result.replacingOccurrences(of: "{journal}", with: String(initials).uppercased())
        }
        result = result.replacingOccurrences(of: "{year}", with: p.year.isEmpty ? "nd" : p.year)
        let key = cleanKey(result)
        return key.isEmpty ? "Paper\(p.id)" : key
    }

    static func render(_ paper: Paper, key: String, options: BibOptions) -> String {
        let preprint = paper.isPreprint
        let type = preprint ? "article" : paper.type
        var lines = ["@\(type.isEmpty ? "misc" : type){\(key),"]
        func add(_ field: String, _ value: String, extra: Bool = false) {
            let include = preprint && field == "url" ? options.preprintURL ?? true
                : options.fields.contains(extra ? "extra" : field)
            guard !value.isEmpty && include else { return }
            // Keep identifiers literal for styles that wrap URLs/DOIs themselves.
            let text = ["doi", "url", "eprint"].contains(field) ? value
                : escape(value, convertSymbols: ["title", "abstract", "note"].contains(field))
            // Preserve capitalization for every title without rewriting TeX groups.
            let protected = field == "title" ? "{\(text)}" : text
            lines.append("  \(field) = {\(protected)},")
        }
        if preprint {
            add("title", paper.title)
            add("author", paper.authors.map(AuthorNames.bib).joined(separator: " and "))
            add("year", paper.year)
            add("journal", "arXiv:" + paper.arxiv)
            add("url", "https://arxiv.org/abs/" + paper.arxiv)
        } else {
            add("author", paper.authors.joined(separator: " and "))
            add("title", paper.title)
            add("journal", paper.journal)
            add("year", paper.year)
        }
        add("volume", paper.volume)
        add("number", paper.number)
        if options.fields.contains("pages") {
            let pages = paper.pages.replacingOccurrences(
                of: #"(?<=\d)\s*[-–—]\s*(?=\d)"#, with: "--", options: .regularExpression)
            add("pages", pages)
        }
        add("month", paper.month)
        add("publisher", paper.publisher)
        add("doi", paper.doi)
        if !preprint {
            add("url", paper.url)
            add("eprint", paper.arxiv)
            if !paper.arxiv.isEmpty { add("archiveprefix", "arXiv") }
        }
        add("abstract", paper.abstract)
        add("note", paper.notes)
        for field in paper.extra.keys.sorted() where !preprint || field != "primaryclass" {
            add(field, paper.extra[field]!, extra: true)
        }
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    // Common symbols in physics titles that plain pdfLaTeX cannot read directly.
    private static let symbols: [Character: String] = {
        let letters = "αβγδεζηθικλμνξοπρστυφχψωΓΔΘΛΞΠΣΥΦΨΩ"
        let names = ("alpha beta gamma delta varepsilon zeta eta theta iota kappa lambda mu nu xi o pi rho " +
                     "sigma tau upsilon phi chi psi omega Gamma Delta Theta Lambda Xi Pi Sigma Upsilon Phi Psi Omega")
        var map = Dictionary(uniqueKeysWithValues: zip(letters, names.split(separator: " ")).map {
            ($0, $1 == "o" ? "o" : "\\" + $1)
        })
        for (n, c) in "₀₁₂₃₄₅₆₇₈₉".enumerated() { map[c] = "{}_{\(n)}" }
        for (n, c) in "⁰¹²³⁴⁵⁶⁷⁸⁹".enumerated() { map[c] = "{}^{\(n)}" }
        map.merge(["±": "\\pm", "×": "\\times", "−": "-", "≤": "\\leq", "≥": "\\geq",
                   "≠": "\\neq", "→": "\\to", "∞": "\\infty", "∼": "\\sim", "≈": "\\approx",
                   "ℏ": "\\hbar", "↑": "\\uparrow", "↓": "\\downarrow"]) { old, _ in old }
        return map
    }()

    // Leave existing commands, groups and math intact. Escape literal punctuation
    // captured as plain text from the page, including ampersands in journal names.
    private static func escape(_ text: String, convertSymbols: Bool) -> String {
        var out = ""
        var escaped = false, math = false
        var groups: [(start: String.Index, math: Bool)] = []
        for char in text {
            if escaped {
                if char == "(" || char == "[" { math = true }
                if char == ")" || char == "]" { math = false }
                escaped = false
            } else {
                switch char {
                case "\\": escaped = true
                case "$": math.toggle()
                case "%", "#", "&": out.append("\\")
                case "_" where !math: out.append("\\")
                case "^" where !math: out += #"\textasciicircum{}"#; continue
                case "{":
                    groups.append((out.endIndex, math))
                    if out.hasSuffix("\\ensuremath") { math = true }
                case "}" where groups.isEmpty: out += #"\textbraceright{}"#; continue
                case "}": math = groups.removeLast().math
                default:
                    if convertSymbols, !char.isASCII, let symbol = symbols[char] {
                        out += "\\ensuremath{\(symbol)}"
                        continue
                    }
                }
            }
            out.append(char)
        }
        for group in groups.reversed() {
            out.replaceSubrange(group.start...group.start, with: #"\textbraceleft{}"#)
        }
        return out
    }

    // Undo the textual substitutions generated here on reimport. In particular,
    // a title beginning with a Greek letter should produce the same citation key.
    fileprivate static func restoreSymbols(_ text: String) -> String {
        guard text.contains("\\") else { return text }
        var restored = text
        if text.contains("\\ensuremath{") {
            for (character, tex) in symbols {
                restored = restored.replacingOccurrences(of: "\\ensuremath{\(tex)}", with: String(character))
            }
        }
        return restored.replacingOccurrences(of: #"\textasciicircum{}"#, with: "^")
            .replacingOccurrences(of: #"\textbraceleft{}"#, with: "{")
            .replacingOccurrences(of: #"\textbraceright{}"#, with: "}")
    }

    struct Batch {
        var papers: [Paper] = []
        var skipped = 0

        mutating func append(_ text: String) throws {
            var reader = BibReader(text)
            try reader.read(into: &self)
        }
    }

    static func parse(_ text: String) throws -> [Paper] {
        var batch = Batch()
        try batch.append(text)
        return batch.papers
    }
}

// Scan the input once, keeping indices into the original text instead of
// copying the file into a token list. Only @string entries define macros.
private struct BibReader {
    private let text: String.UnicodeScalarView
    private var index: String.Index
    private var strings: [String: String] = [:]

    init(_ input: String) {
        text = input.unicodeScalars
        index = text.startIndex
    }

    private func error(_ message: String) -> NSError {
        let line = text[..<index].reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
        return NSError(domain: "BibTeX", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "BibTeX line \(line) — \(message)"
        ])
    }

    private var atEnd: Bool { index == text.endIndex }
    private var current: Unicode.Scalar { atEnd ? "\0" : text[index] }
    private mutating func advance() { text.formIndex(after: &index) }
    private mutating func take(_ ch: Unicode.Scalar) -> Bool {
        guard current == ch else { return false }
        advance()
        return true
    }

    private mutating func skipSpace() {
        while !atEnd {
            if current == "%" {
                while !atEnd && current != "\n" { advance() }
            } else if current.properties.isWhitespace { advance() }
            else { break }
        }
    }

    private mutating func token() -> String {
        let start = index
        while !atEnd && !current.properties.isWhitespace {
            switch current {
            case "\"", "#", "%", "(", ")", ",", "=", "{", "}": return String(text[start..<index])
            default: advance()
            }
        }
        return String(text[start..<index])
    }

    private mutating func grouped(until close: Unicode.Scalar) throws -> String {
        let start = index
        var depth = 0
        while !atEnd {
            if depth == 0 && current == close {
                let value = String(text[start..<index])
                advance()
                return value
            }
            if take("\\") {
                if !atEnd { advance() }
                continue
            }
            if current == "{" { depth += 1 }
            if current == "}" { depth -= 1 }
            advance()
        }
        throw error("Unclosed field or comment.")
    }

    private mutating func value() throws -> String {
        var result = ""
        repeat {
            skipSpace()
            if take("{") { result += try grouped(until: "}") }
            else if take("\"") { result += try grouped(until: "\"") }
            else {
                let name = token()
                guard !name.isEmpty else { throw error("Expected a field value.") }
                result += strings[name.lowercased()] ?? name
                if result.utf8.count > 4_194_304 { throw error("String expansion is too large.") }
            }
            skipSpace()
        } while take("#")
        return result
    }

    mutating func read(into batch: inout BibTeX.Batch) throws {
        let before = batch.papers.count + batch.skipped
        while !atEnd {
            skipSpace()
            guard !atEnd else { break }
            guard take("@") else { advance(); continue }
            skipSpace()
            let type = token().lowercased()
            skipSpace()
            let close: Unicode.Scalar
            if take("{") { close = "}" }
            else if take("(") { close = ")" }
            else { continue }
            if type == "comment" || type == "preamble" {
                _ = try grouped(until: close)
                continue
            }
            skipSpace()
            var key = ""
            if type != "string" {
                let start = index
                while !atEnd && current != close && current != "," { advance() }
                key = String(text[start..<index]).trimmingCharacters(in: .whitespacesAndNewlines)
                if take(close) {
                    batch.skipped += 1
                    continue
                }
                guard take(",") else { throw error("Expected a comma after the citation key.") }
            }
            var fields: [String: String] = [:]
            skipSpace()
            while !take(close) {
                let field = token().lowercased()
                skipSpace()
                guard !field.isEmpty, take("=") else { throw error("Expected a field name and ‘=’.") }
                let raw = try value()
                if type == "string" { strings[field] = raw }
                else { fields[field] = raw.trimmingCharacters(in: .whitespacesAndNewlines) }
                guard take(",") || current == close else { throw error("Expected a comma after \(field).") }
                skipSpace()
            }
            if type == "string" { continue }
            let paper = paper(type: type, key: key, fields: fields)
            // REVTeX footnotes and real preprints can both use @misc.
            guard Self.hasContent(paper.title), paper.authors.contains(where: Self.hasContent) else {
                batch.skipped += 1
                continue
            }
            batch.papers.append(paper)
        }
        if batch.papers.count + batch.skipped == before { throw error("No bibliography entries found.") }
    }

    private static func hasContent(_ text: String) -> Bool {
        text.contains { !$0.isWhitespace && $0 != "{" && $0 != "}" && $0 != "~" }
    }

    private func paper(type: String, key: String, fields f: [String: String]) -> Paper {
        var paper = Paper()
        paper.key = key
        paper.type = type
        var title = f["title"] ?? ""
        // Remove only an outer capitalization guard, keeping groups inside math.
        if title.first == "{" && title.last == "}" {
            var depth = 0
            for index in title.indices {
                if title[index] == "{" { depth += 1 }
                if title[index] == "}" { depth -= 1 }
                if depth == 0 {
                    if index == title.index(before: title.endIndex) { title = String(title.dropFirst().dropLast()) }
                    break
                }
            }
        }
        paper.title = BibTeX.restoreSymbols(title)
        paper.authors = Self.authors(f["author"] ?? "")
        paper.journal = f["journal"] ?? f["journaltitle"] ?? ""
        paper.abstract = BibTeX.restoreSymbols(f["abstract"] ?? "")
        let date = (f["date"] ?? "").split(separator: "-", omittingEmptySubsequences: false)
        paper.year = f["year"] ?? String(date.first?.prefix(4) ?? "")
        paper.volume = f["volume"] ?? ""
        paper.number = f["number"] ?? f["issue"] ?? ""
        paper.pages = f["pages"] ?? f["eid"] ?? ""
        paper.month = f["month"] ?? ""
        if paper.month.isEmpty, date.count > 1, date[0] == paper.year,
           let month = Int(date[1]), (1...12).contains(month) { paper.month = String(month) }
        paper.publisher = f["publisher"] ?? ""
        paper.notes = BibTeX.restoreSymbols(f["note"] ?? f["annote"] ?? "")
        paper.doi = f["doi"] ?? ""
        paper.url = f["url"] ?? ""
        let archive = f["archiveprefix"] ?? f["eprinttype"] ?? ""
        if archive.isEmpty || archive.lowercased() == "arxiv" { paper.arxiv = f["eprint"] ?? f["arxiv"] ?? "" }
        if paper.arxiv.isEmpty { paper.arxiv = paper.journalArxivID }
        for field in ["booktitle", "series", "editor", "edition", "address", "isbn", "issn",
                      "institution", "organization", "school", "chapter", "howpublished", "primaryclass"] {
            paper.extra[field] = f[field]
        }
        return paper
    }

    // BibTeX separates people with a top-level "and". Do not split organizations.
    private static func authors(_ text: String) -> [String] {
        var result: [String] = []
        var name: [Substring] = []
        var depth = 0
        for part in text.split(whereSeparator: \.isWhitespace) {
            if depth == 0 && part.lowercased() == "and" {
                if !name.isEmpty { result.append(name.joined(separator: " ")) }
                name.removeAll()
                continue
            }
            for c in part {
                if c == "{" { depth += 1 }
                if c == "}" { depth -= 1 }
            }
            name.append(part)
        }
        if !name.isEmpty { result.append(name.joined(separator: " ")) }
        return result
    }
}
