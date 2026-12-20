import Foundation
import SQLite3

struct Folder: Equatable {
    let id: Int64
    let name: String
    let parent: Int64?
}

struct ImportResult {
    let id: Int64
    let action: String
    let title: String
}

private struct LibraryError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// Each process owns its connection. A write transaction covers both matching and
// inserting, so concurrent captures cannot create two copies of the same paper.
final class Store {
    private let db: OpaquePointer
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw LibraryError("Unable to open the library at \(url.path).")
        }
        db = handle
        sqlite3_busy_timeout(db, 5_000)
        try execute("PRAGMA foreign_keys = ON; PRAGMA cache_size = -1024;")
        let version = try query("PRAGMA user_version") { sqlite3_column_int($0, 0) }.first
        guard version == 0 || version == 1 else {
            throw LibraryError("This library needs a newer version of Lattice.")
        }
        if version == 0 {
            // WAL persists on disk. If another process is already initializing
            // the file, let BEGIN IMMEDIATE wait for it to finish.
            let mode = sqlite3_exec(db, "PRAGMA journal_mode = WAL", nil, nil, nil)
            guard mode == SQLITE_OK || mode == SQLITE_BUSY else { throw failure() }
            try transaction {
                try execute("""
                    CREATE TABLE IF NOT EXISTS papers (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        title TEXT, authors TEXT, journal TEXT, year TEXT,
                        volume TEXT, number TEXT, pages TEXT,
                        doi TEXT COLLATE NOCASE UNIQUE, url TEXT,
                        arxiv TEXT COLLATE NOCASE UNIQUE, publisher TEXT,
                        month TEXT, type TEXT, citekey TEXT, abstract TEXT,
                        notes TEXT, extra TEXT, title_match TEXT
                    );
                    CREATE INDEX IF NOT EXISTS title_index ON papers(title_match);
                    CREATE TABLE IF NOT EXISTS folders (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        name TEXT NOT NULL,
                        parent INTEGER REFERENCES folders(id) ON DELETE CASCADE
                    );
                    CREATE UNIQUE INDEX IF NOT EXISTS folder_names
                        ON folders(IFNULL(parent, 0), name COLLATE NOCASE);
                    CREATE TABLE IF NOT EXISTS memberships (
                        paper INTEGER REFERENCES papers(id) ON DELETE CASCADE,
                        folder INTEGER REFERENCES folders(id) ON DELETE CASCADE,
                        PRIMARY KEY (paper, folder)
                    ) WITHOUT ROWID;
                    CREATE INDEX IF NOT EXISTS folder_index ON memberships(folder);
                    CREATE TABLE IF NOT EXISTS capture (
                        singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                        paper INTEGER REFERENCES papers(id) ON DELETE CASCADE
                    );
                    PRAGMA user_version = 1;
                    """)
            }
        }
    }

    deinit { sqlite3_close(db) }

    // The main table never loads long text fields. Only details, editing and
    // export need the rest of a paper.
    private static let summary = """
        title, authors, journal, year, volume, number, pages, doi, url, arxiv,
        publisher, month, type, citekey
        """
    private static let fields = summary + ", abstract, notes, extra"

    func papers() throws -> [Paper] {
        try query("SELECT id, \(Self.summary) FROM papers ORDER BY id DESC") {
            try readPaper($0, full: false)
        }
    }

    func paper(_ id: Int64) throws -> Paper? {
        try query("SELECT id, \(Self.fields) FROM papers WHERE id = ?", [.id(id)]) {
            try readPaper($0, full: true)
        }.first
    }

    private func readPaper(_ row: OpaquePointer, full: Bool) throws -> Paper {
        func text(_ i: Int32) -> String { string(row, i) }
        var paper = Paper(
            id: sqlite3_column_int64(row, 0), title: text(1),
            authors: try decoder.decode([String].self, from: Data(text(2).utf8)),
            journal: text(3), year: text(4), volume: text(5), number: text(6),
            pages: text(7), doi: text(8), url: text(9), arxiv: text(10),
            publisher: text(11), month: text(12), type: text(13), key: text(14)
        )
        if paper.arxiv.isEmpty && !paper.journal.isEmpty { paper.arxiv = paper.journalArxivID }
        if full {
            paper.abstract = text(15)
            paper.notes = text(16)
            paper.extra = try decoder.decode([String: String].self, from: Data(text(17).utf8))
        }
        return paper
    }

    private func save(_ p: Paper) throws -> Int64 {
        let values: [Value] = [
            .text(p.title), .text(String(decoding: try encoder.encode(p.authors), as: UTF8.self)),
            .text(p.journal), .text(p.year), .text(p.volume), .text(p.number),
            .text(p.pages), .identifier(p.doi), .text(p.url), .identifier(p.arxiv),
            .text(p.publisher), .text(p.month), .text(p.type), .text(p.key),
            .text(p.abstract), .text(p.notes),
            .text(String(decoding: try encoder.encode(p.extra), as: UTF8.self)),
            .text(p.titleMatch)
        ]
        let slots = Array(repeating: "?", count: values.count).joined(separator: ",")
        let columns = Self.fields + ", title_match"
        if p.id == 0 {
            try run("INSERT INTO papers (\(columns)) VALUES (\(slots))", values)
            return sqlite3_last_insert_rowid(db)
        }
        try run("UPDATE papers SET (\(columns)) = (\(slots)) WHERE id = ?", values + [.id(p.id)])
        guard sqlite3_changes(db) == 1 else { throw LibraryError("Paper no longer exists.") }
        return p.id
    }

    // Prefer identifiers. A title match is only useful if the authors agree,
    // there is a single candidate and neither identifier contradicts it.
    private func matches(_ p: Paper) throws -> [Paper] {
        let select = "SELECT id, \(Self.fields) FROM papers WHERE id != ? AND "
        if !p.doi.isEmpty || !p.arxiv.isEmpty {
            let strong = try query(select + "(doi = ? OR arxiv = ?) ORDER BY id",
                                   [.id(p.id), .identifier(p.doi), .identifier(p.arxiv)]) {
                try readPaper($0, full: true)
            }
            if !strong.isEmpty { return strong }
        }
        let candidates = try query(select + "title_match = ?", [.id(p.id), .text(p.titleMatch)]) {
            try readPaper($0, full: true)
        }.filter { $0.resembles(p) }
        return candidates.count == 1 ? candidates : []
    }

    private func saveImport(_ input: Paper, folder: Int64?, checkedAgainst source: Paper? = nil) throws -> ImportResult {
        var p = input
        p.id = 0
        try p.clean()
        if p.published { p.journal = Journal.abbreviate(p.journal) }
        if p.isPreprint { p.type = "article" }
        let existing = try matches(p)
        var action = "added"
        if var old = existing.first {
            // A capture can connect an earlier arXiv-only record to a
            // separately imported DOI-only record, even after a title change.
            for other in existing.dropFirst() {
                guard old.compatibleIDs(other) else {
                    throw LibraryError("The DOI and arXiv ID belong to different papers. Check their identifiers.")
                }
                old.fill(from: other)
                try run("""
                    INSERT OR IGNORE INTO memberships(paper, folder)
                    SELECT ?, folder FROM memberships WHERE paper = ?
                    """, [.id(old.id), .id(other.id)])
                try run("UPDATE capture SET paper = ? WHERE paper = ?", [.id(old.id), .id(other.id)])
                try run("DELETE FROM papers WHERE id = ?", [.id(other.id)])
            }
            old.fill(from: p)
            // Only a verified journal lookup can replace existing titles and
            // bylines. An ordinary repeat import still respects local edits.
            if let source {
                if p.title != source.title { old.title = p.title }
                if !p.authors.isEmpty && p.authors != source.authors { old.authors = p.authors }
            }
            if old.published { old.journal = Journal.abbreviate(old.journal) }
            if old.isPreprint { old.type = "article" }
            p = old
            action = existing.count > 1 || p != existing.first ? "updated" : "unchanged"
        }
        let id = action == "unchanged" ? p.id : try save(p)
        if let folder {
            try membership(id, folder: folder, included: true)
            if action == "unchanged" && sqlite3_changes(db) > 0 { action = "updated" }
        }
        return ImportResult(id: id, action: action, title: p.title)
    }

    // Recheck the row inside the same transaction as the merge. A late lookup
    // must not recreate a deleted paper or undo an edit to its identifiers.
    func applyPublication(_ publication: Paper, to source: Paper) throws -> Int64? {
        try transaction {
            guard let current = try paper(source.id), current.canCheckPublication,
                  current.arxiv == source.arxiv, current.doi == source.doi,
                  current.journal == source.journal, current.year == source.year, current.month == source.month,
                  current.title == source.title, current.authors == source.authors,
                  publication.published, !publication.doi.isEmpty, publication.arxiv == source.arxiv,
                  current.compatibleIDs(publication) else { return nil }
            return try saveImport(publication, folder: nil, checkedAgainst: source).id
        }
    }

    func ingest(_ papers: [Paper], folder: Int64? = nil, capture: Bool = false) throws -> [ImportResult] {
        try transaction {
            let results = try papers.map { try saveImport($0, folder: folder) }
            if capture, let last = results.last {
                try run("INSERT OR REPLACE INTO capture VALUES (1, ?)", [.id(last.id)])
            }
            return results
        }
    }

    func consumeCapture() throws -> Int64? {
        try transaction {
            let id = try query("SELECT paper FROM capture") { sqlite3_column_int64($0, 0) }.first
            if id != nil { try run("DELETE FROM capture") }
            return id
        }
    }

    func update(_ paper: Paper) throws {
        var p = paper
        try p.clean()
        try transaction {
            guard p.id > 0 else { throw LibraryError("Paper no longer exists.") }
            guard try matches(p).isEmpty else {
                throw LibraryError("These details match another paper in your library.")
            }
            _ = try save(p)
        }
    }

    func updateNotes(_ id: Int64, notes: String) throws {
        try run("UPDATE papers SET notes = ? WHERE id = ?", [.text(notes), .id(id)])
        guard sqlite3_changes(db) == 1 else { throw LibraryError("Paper no longer exists.") }
    }

    func delete(_ ids: [Int64]) throws {
        try transaction {
            for id in ids { try run("DELETE FROM papers WHERE id = ?", [.id(id)]) }
        }
    }

    func folders() throws -> [Folder] {
        try query("SELECT id, name, parent FROM folders ORDER BY name COLLATE NOCASE") { row in
            Folder(id: sqlite3_column_int64(row, 0), name: string(row, 1),
                   parent: sqlite3_column_type(row, 2) == SQLITE_NULL ? nil : sqlite3_column_int64(row, 2))
        }
    }

    private func folderName(_ raw: String) throws -> Value {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw LibraryError("Please enter a folder name.") }
        return .text(name)
    }

    func addFolder(_ name: String, parent: Int64?) throws -> Int64 {
        try run("INSERT INTO folders(name, parent) VALUES (?, ?)", [try folderName(name), .id(parent)])
        return sqlite3_last_insert_rowid(db)
    }

    func renameFolder(_ id: Int64, name: String) throws {
        try run("UPDATE folders SET name = ? WHERE id = ?", [try folderName(name), .id(id)])
    }

    func deleteFolder(_ id: Int64) throws {
        try run("DELETE FROM folders WHERE id = ?", [.id(id)])
    }

    func memberships() throws -> [Int64: Set<Int64>] {
        var result: [Int64: Set<Int64>] = [:]
        _ = try query("SELECT paper, folder FROM memberships") { row in
            result[sqlite3_column_int64(row, 0), default: []].insert(sqlite3_column_int64(row, 1))
            return ()
        }
        return result
    }

    private func membership(_ id: Int64, folder: Int64, included: Bool) throws {
        let sql = included ? "INSERT OR IGNORE INTO memberships VALUES (?, ?)"
                           : "DELETE FROM memberships WHERE paper = ? AND folder = ?"
        try run(sql, [.id(id), .id(folder)])
    }

    func setMembership(_ ids: [Int64], folder: Int64, included: Bool) throws {
        try transaction {
            for id in ids { try membership(id, folder: folder, included: included) }
        }
    }

    // MARK: - SQLite

    private enum Value {
        case id(Int64?)
        case text(String)
        static func identifier(_ value: String) -> Value { value.isEmpty ? .id(nil) : .text(value) }
    }

    private func failure() -> LibraryError {
        let message = String(cString: sqlite3_errmsg(db))
        if message.contains("folder_names") { return LibraryError("A folder with that name already exists here.") }
        return LibraryError(message)
    }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
    }

    private func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func string(_ row: OpaquePointer, _ i: Int32) -> String {
        guard let bytes = sqlite3_column_text(row, i) else { return "" }
        return String(decoding: UnsafeBufferPointer(start: bytes, count: Int(sqlite3_column_bytes(row, i))), as: UTF8.self)
    }

    private func run(_ sql: String, _ values: [Value] = []) throws {
        _ = try query(sql, values) { _ in () }
    }

    private func query<T>(_ sql: String, _ values: [Value] = [],
                          _ map: (OpaquePointer) throws -> T) throws -> [T] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw failure() }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() {
            let i = Int32(index + 1)
            let status: Int32
            switch value {
            case .id(let id?):
                status = sqlite3_bind_int64(statement, i, id)
            case .id(nil):
                status = sqlite3_bind_null(statement, i)
            case .text(let text):
                let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                status = sqlite3_bind_text(statement, i, text, Int32(text.utf8.count), transient)
            }
            guard status == SQLITE_OK else { throw failure() }
        }
        var result: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: result.append(try map(statement))
            case SQLITE_DONE: return result
            default: throw failure()
            }
        }
    }
}

private extension Paper {
    mutating func clean() throws {
        func trimmed(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
        for field in [\Paper.title, \.journal, \.year, \.volume, \.number, \.pages, \.doi,
                      \.url, \.arxiv, \.publisher, \.month, \.type, \.key, \.abstract] {
            self[keyPath: field] = trimmed(self[keyPath: field])
        }
        authors = authors.map(trimmed).filter { !$0.isEmpty }
        guard !title.isEmpty else { throw LibraryError("A title is required for each paper.") }
        if arxiv.isEmpty { arxiv = journalArxivID }
        if let link = URL(string: url), let host = link.host?.lowercased() {
            if doi.isEmpty, ["doi.org", "dx.doi.org"].contains(host) {
                doi = String(link.path.dropFirst())
            }
            if arxiv.isEmpty, host == "arxiv.org" || host.hasSuffix(".arxiv.org"),
               ["abs", "pdf", "html"].contains(link.pathComponents.dropFirst().first ?? "") {
                arxiv = link.pathComponents.dropFirst(2).joined(separator: "/")
            }
        }
        if !doi.isEmpty {
            doi = doi.replacingOccurrences(of: #"(?i)^doi:\s*"#, with: "", options: .regularExpression)
            if let link = URL(string: doi), ["doi.org", "dx.doi.org"].contains(link.host?.lowercased() ?? "") {
                doi = String(link.path.dropFirst())
            }
            let prefix = "10.48550/arxiv."
            if doi.lowercased().hasPrefix(prefix) {
                if arxiv.isEmpty { arxiv = String(doi.dropFirst(prefix.count)) }
                doi = ""
            }
        }
        if !arxiv.isEmpty {
            arxiv = arxiv.replacingOccurrences(
                of: #"(?i)^(?:arxiv:\s*|https?://(?:\w+\.)?arxiv\.org/(?:abs|pdf|html)/|(?:https?://doi\.org/)?10\.48550/arxiv\.)"#,
                with: "", options: .regularExpression)
            arxiv = arxiv.replacingOccurrences(of: #"(?i)(?:v\d+)?(?:\.pdf)?/?(?:[?#\s].*)?$"#,
                                               with: "", options: .regularExpression)
        }
    }

    var titleMatch: String {
        // Keep signs and numbers: small formula changes can distinguish papers.
        title.lowercased().filter { !$0.isWhitespace && !"{}$".contains($0) }
    }

    func compatibleIDs(_ other: Paper) -> Bool {
        (doi.isEmpty || other.doi.isEmpty || doi.caseInsensitiveCompare(other.doi) == .orderedSame) &&
        (arxiv.isEmpty || other.arxiv.isEmpty || arxiv.caseInsensitiveCompare(other.arxiv) == .orderedSame)
    }

    static func sameAuthor(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        func name(_ value: String) -> (String, Character?) {
            let parts = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                .split(separator: ",", maxSplits: 1)
            let words = parts.first?.split(whereSeparator: \.isWhitespace) ?? []
            let family = (words.last ?? "").filter(\.isLetter)
            let given = parts.count > 1 ? parts.last?.first(where: \.isLetter) : words.dropLast().first?.first(where: \.isLetter)
            return (family, given)
        }
        let (family, initial) = name(a)
        let (surname, first) = name(b)
        return !family.isEmpty && family == surname && (initial == first || initial == nil || first == nil)
    }

    func resembles(_ other: Paper) -> Bool {
        guard compatibleIDs(other) else { return false }
        guard let a = authors.first, let b = other.authors.first else {
            return (!url.isEmpty && url == other.url) || (authors == other.authors && year == other.year)
        }
        guard Self.sameAuthor(a, b) else { return false }
        if let a = Double(year), let b = Double(other.year), published == other.published {
            return abs(a - b) <= 1
        }
        return true
    }

    mutating func fill(from incoming: Paper) {
        // A publication supersedes the preprint's bibliographic details.
        let promote = !published && incoming.published
        let olderDraft = published && !incoming.published && !incoming.arxiv.isEmpty
        if !olderDraft && authors.count < incoming.authors.count && zip(authors, incoming.authors).allSatisfy(Self.sameAuthor) {
            authors += incoming.authors.dropFirst(authors.count)
        }
        if promote {
            type = "article"
            month = incoming.month
        }
        if url.isEmpty || (promote && !incoming.url.isEmpty) { url = incoming.url }
        for field in [\Paper.abstract, \.doi, \.arxiv, \.key] where self[keyPath: field].isEmpty {
            self[keyPath: field] = incoming[keyPath: field]
        }
        for field in [\Paper.journal, \.year, \.month, \.volume, \.number, \.pages, \.publisher] {
            if field == \Paper.month && !incoming.year.isEmpty && year != incoming.year { continue }
            if !olderDraft && !incoming[keyPath: field].isEmpty && (promote || self[keyPath: field].isEmpty) {
                self[keyPath: field] = incoming[keyPath: field]
            }
        }
        extra.merge(incoming.extra) { old, new in old.isEmpty ? new : old }
        if !incoming.notes.isEmpty && !notes.contains(incoming.notes) {
            notes += (notes.isEmpty ? "" : "\n\n") + incoming.notes
        }
    }
}
