import Foundation

/// Describes every page by what it says, for search by meaning: one vector per page, in the index (Engine/embed.py).
/// Books are described newest first, one transaction each, and again only when their text changes.
struct PageMeaning {
    private struct Unreadable: LocalizedError { var errorDescription: String? { "a page's text in the index is damaged" } }

    private static let model = "bge-m3"
    /// Only the start of a long page is read.
    private static let maxLetters = 2000
    /// Shorter pages (blank, plates, a running head) get no vector.
    private static let minLetters = 50
    private static let batch = 32
    private static let stopCheckEvery = 60.0

    let home: EngineHome

    /// Describes the books that wait. One that the server fails on is skipped, and tried again next time; a server that
    /// does not start or that dies is an error.
    func run(shouldStop: () -> Bool) throws {
        let journal = Journal(home: home)
        EmbeddingServer.stopOrphans(home.programs)
        guard let tools = home.embedding, let path = try IndexFile.current(home: home) else {
            return journal.note("search by meaning: llama-server or the \(Self.model) model is missing, skipped")
        }
        let db = try IndexBuild.open(path)
        defer { IndexBuild.finish(db) }
        let books = try waiting(db)
        guard !books.isEmpty, !shouldStop() else { return }
        journal.note("search by meaning: \(books.count) books to describe")
        let server = try EmbeddingServer(server: tools.server, model: tools.model, programs: home.programs)
        defer { server.stop() }
        var checked = ContinuousClock.now
        for (n, book) in books.enumerated() {
            say("@meaning \(n) \(books.count)")
            do {
                try autoreleasepool { try describe(book.id, stamp: book.stamp, db, server) }
            } catch where !(error is DatabaseError) {
                guard server.isAlive else {
                    throw EmbeddingServer.Trouble(errorDescription: "llama-server stopped while describing book \(book.id): \(error.localizedDescription)")
                }
                journal.note("search by meaning: book \(book.id) skipped: \(error.localizedDescription)")
            }
            if ContinuousClock.now - checked >= .seconds(Self.stopCheckEvery) {
                checked = .now
                if shouldStop() { return journal.note("search by meaning: stopping after \(n + 1) books") }
            }
        }
        say("@meaning \(books.count) \(books.count)")
    }

    /// The books not yet described with the text they have now, newest first.
    private func waiting(_ db: Database) throws -> [(id: Int64, stamp: DatabaseValue)] {
        try db.run("""
            SELECT b.id, b.text_stamp FROM books b LEFT JOIN embedded e ON e.book = b.id
            WHERE e.book IS NULL OR e.stamp != b.text_stamp OR e.model != ? ORDER BY b.added DESC
            """, [.string(Self.model)]).compactMap { row in row[0].integer.map { ($0, row[1]) } }
    }

    private func describe(_ book: Int64, stamp: DatabaseValue, _ db: Database, _ server: EmbeddingServer) throws {
        let ids = IndexSchema.pages(of: book), range: [DatabaseValue] = [.integer(ids.lowerBound), .integer(ids.upperBound)]
        let pages = try db.run("SELECT id, z FROM pages WHERE id BETWEEN ? AND ?", range).compactMap(Self.page)
        var rows: [[DatabaseValue]] = []
        for start in stride(from: 0, to: pages.count, by: Self.batch) {
            let some = pages[start..<min(start + Self.batch, pages.count)]
            for (page, vector) in zip(some, try server.vectors(for: some.map(\.text))) {
                rows.append([.integer(page.id), .blob(try PackedVector.pack(vector))])
            }
        }
        try db.transaction {
            try db.run("DELETE FROM vectors WHERE id BETWEEN ? AND ?", range)
            for row in rows { try db.run("INSERT INTO vectors VALUES(?, ?)", row) }
            try db.run("INSERT OR REPLACE INTO embedded VALUES(?, ?, ?)", [.integer(book), stamp, .string(Self.model)])
        }
    }

    /// The start of a page's text; nil when it has too little to say anything.
    private static func page(_ row: [DatabaseValue]) throws -> (id: Int64, text: String)? {
        guard let id = row[0].integer, case .blob(let packed) = row[1] else { return nil }
        guard let text = PackedText.unpack(packed)?.cleaned else { throw Unreadable() }
        return text.codePoints >= minLetters ? (id, String(text.unicodeScalars.prefix(maxLetters))) : nil
    }
}

/// A vector as the index keeps it: a scale, and a byte for each part, so that part ≈ byte × scale.
enum PackedVector {
    struct NotANumber: Error {}

    /// Of length 1.
    static func unit(_ vector: [Double]) -> [Double] {
        let length = pow(PythonMath.sum(vector.lazy.map { $0 * $0 }), 0.5)
        return vector.map { $0 / (length == 0 ? 1 : length) }
    }

    static func pack(_ vector: [Double]) throws -> Data {
        let unit = unit(vector)
        let peak = unit.map(abs).max() ?? 0, scale = (peak == 0 ? 1 : peak) / 127
        guard scale.isFinite, unit.allSatisfy(\.isFinite) else { throw NotANumber() }
        let parts = unit.map { UInt8(bitPattern: Int8(($0 / scale).rounded(.toNearestOrEven))) }
        return withUnsafeBytes(of: Float(scale).bitPattern.littleEndian) { Data($0) } + parts
    }
}
