import Foundation

/// What a book is about, as the index keeps it: a scale, and a byte for each part.
struct BookVector: Sendable {
    private let scale: Double, parts: [Int8]

    init?(_ stored: DatabaseValue) {
        guard case .blob(let data) = stored, data.count > 4 else { return nil }
        let bytes = [UInt8](data)
        scale = Double(Float(bitPattern: bytes[..<4].enumerated().reduce(0) { $0 | UInt32($1.element) << UInt32(8 * $1.offset) }))
        parts = bytes[4...].map { Int8(bitPattern: $0) }
    }

    /// Cosine of the two.
    func likeness(_ other: BookVector) -> Double {
        let product = parts.withUnsafeBufferPointer { one in
            other.parts.withUnsafeBufferPointer { two in
                var sum: Int32 = 0
                for n in 0..<min(one.count, two.count) { sum &+= Int32(one[n]) * Int32(two[n]) }
                return sum
            }
        }
        return scale * other.scale * Double(product)
    }
}

/// One vector per book, in a small database of their own beside the index, by book key, so that a rebuild of the index
/// keeps them (Engine/book_vectors.py). The app and AnaZetesis read the same file.
struct BookVectors {
    private static let model = "bge-m3", recipe = 1, batch = 32, stopCheckEvery = 60.0
    /// Where in the book the passages come from, as shares of its pages, past the cover and into the body.
    private static let passagesAt = [0.02, 0.08, 0.2, 0.4, 0.6, 0.8], passageLetters = 330, minPassage = 80

    let home: EngineHome

    var isAvailable: Bool { home.embedding != nil }

    /// Opens the vectors; a damaged file is replaced by an empty one, and its books described again.
    private func open() throws -> Database {
        try home.supportFolder.makeFolder()
        do {
            return try opened()
        } catch let error as DatabaseError where error.isDamaged {
            Journal(home: home).note("the book vectors are damaged and are made again: \(error.localizedDescription)")
            for part in ["", "-journal"] { unlink(home.bookVectors.text + part) }
            return try opened()
        }
    }

    private func opened() throws -> Database {
        let db = try Database(home.bookVectors, creating: true)
        try db.script("CREATE TABLE IF NOT EXISTS book_vectors(key TEXT PRIMARY KEY, stamp TEXT NOT NULL, v BLOB NOT NULL)")
        return db
    }

    // MARK: Reading

    /// The vector of every described book.
    func all() throws -> Ordered<ExactText, BookVector> {
        guard home.bookVectors.exists else { return Ordered() }
        return try open().run("SELECT key, v FROM book_vectors").reduce(into: Ordered()) { found, row in
            guard let key = row[0].string, let vector = BookVector(row[1]) else { return }
            found[ExactText(key), default: vector] = vector
        }
    }

    /// Drops the vectors of books no longer in the library.
    private func forget(allBut kept: Set<ExactText>) throws {
        guard home.bookVectors.exists else { return }
        let db = try open()
        try db.transaction {
            for case .text(let key) in try db.run("SELECT key FROM book_vectors").map({ $0[0] }) where !kept.contains(key) {
                try db.run("DELETE FROM book_vectors WHERE key = ?", [.text(key)])
            }
        }
    }

    // MARK: Describing

    /// Brings the vectors of the whole library up to date; how many books were waiting.
    func refreshAll(shouldStop: () -> Bool) throws -> Int {
        let books = try IndexedBook.all(home: home)
        try forget(allBut: Set(books.map(\.key)))
        return try refresh(books, shouldStop: shouldStop)
    }

    /// Describes those that are new or changed; how many were waiting.
    @discardableResult
    func refresh(_ books: [IndexedBook], shouldStop: () -> Bool = { false }) throws -> Int {
        guard let tools = home.embedding else { return 0 }
        let db = try open()
        let known = Dictionary(try db.run("SELECT key, stamp FROM book_vectors").map { (ExactText($0[0].string ?? ""), $0[1].string) }) { $1 }
        let waiting = books.filter { known[$0.key]?.map { ExactText($0) } != ExactText(stamp(of: $0)) }
        if waiting.isEmpty { return 0 }
        EmbeddingServer.stopOrphans(home.programs)
        let server = try EmbeddingServer(server: tools.server, model: tools.model, programs: home.programs)
        defer { server.stop() }
        var checked = ContinuousClock.now
        for start in stride(from: 0, to: waiting.count, by: Self.batch) {
            say("@books \(start) \(waiting.count)")
            try describe(Array(waiting[start..<min(start + Self.batch, waiting.count)]), db, server)
            if ContinuousClock.now - checked >= .seconds(Self.stopCheckEvery) {
                checked = .now
                if shouldStop() { break }
            }
        }
        return waiting.count
    }

    private func stamp(of book: IndexedBook) -> String {
        "\(Self.model):\(Self.recipe):\(TextCache(key: book.key, home: home).stamp):\(book.title)|\(book.author)"
    }

    private func heading(of book: IndexedBook) -> String { "\(book.title). \(book.author)" }

    /// The book's heading and passages from several places in its text.
    private func digest(of book: IndexedBook) throws -> String {
        let pages = try book.pages(TextCache(key: book.key, home: home))
        let places = pages.isEmpty ? [] : Self.passagesAt.map { Int(Double(pages.count) * $0) }.distinct
        let passages = places.map { pages[$0].text.cleaned }.filter { $0.codePoints > Self.minPassage }
        return ([heading(of: book)] + passages.map { String($0.unicodeScalars.prefix(Self.passageLetters)) }).joined(separator: "\n")
    }

    /// Describes a batch; when it fails, each of its books alone, so one bad book costs only itself.
    private func describe(_ books: [IndexedBook], _ db: Database, _ server: EmbeddingServer) throws {
        var rows: [[DatabaseValue]] = []
        do {
            let stamps = books.map(stamp)  // before reading: a text that changes meanwhile is read again
            let headings = try server.vectors(for: books.map(heading)), digests = try server.vectors(for: books.map(digest))
            for (n, book) in books.enumerated() {
                let both = zip(PackedVector.unit(headings[n]), PackedVector.unit(digests[n])).map { $0 + $1 }
                rows.append([.text(book.key), .string(stamps[n]), .blob(try PackedVector.pack(both))])
            }
        } catch {
            guard server.isAlive else {
                throw EmbeddingServer.Trouble(errorDescription: "llama-server stopped while describing books: \(error.localizedDescription)")
            }
            guard books.count > 1 else {
                return Journal(home: home).note("sorting by meaning: \(books[0].key.string) skipped: \(error.localizedDescription)")
            }
            for book in books { try describe([book], db, server) }
            return
        }
        try db.transaction { for row in rows { try db.run("INSERT OR REPLACE INTO book_vectors VALUES(?, ?, ?)", row) } }
    }

    // MARK: Names

    /// The vectors of the parts of each topic's name, worked out once for each; none without a model.
    func names(of topics: [ExactText]) throws -> [(topic: ExactText, parts: [BookVector])] {
        let wanted = topics.map { (topic: $0, parts: Witnesses.parts(ofName: $0.string)) }, parts = Set(wanted.flatMap(\.parts)).sorted()
        guard let tools = home.embedding, !parts.isEmpty else { return [] }
        let db = try open()
        try db.script("CREATE TABLE IF NOT EXISTS names(name TEXT PRIMARY KEY, model TEXT NOT NULL, v BLOB NOT NULL)")
        func known() throws -> [Letters: BookVector] {
            let rows = try db.run("SELECT name, v FROM names WHERE model = ?", [.string(Self.model)])
            return Dictionary(rows.compactMap { row in BookVector(row[1]).map { ((row[0].string ?? "").letters, $0) } }) { $1 }
        }
        var vectors = try known()
        let new = parts.filter { vectors[$0] == nil }
        if !new.isEmpty {
            EmbeddingServer.stopOrphans(home.programs)
            let server = try EmbeddingServer(server: tools.server, model: tools.model, programs: home.programs)
            defer { server.stop() }
            var made: [Data] = []
            for start in stride(from: 0, to: new.count, by: Self.batch) {
                made += try server.vectors(for: new[start..<min(start + Self.batch, new.count)].map(\.string)).map(PackedVector.pack)
            }
            try db.transaction {
                for (name, vector) in zip(new, made) {
                    try db.run("INSERT OR REPLACE INTO names VALUES(?, ?, ?)", [.string(name.string), .string(Self.model), .blob(vector)])
                }
            }
            vectors = try known()
        }
        return wanted.map { ($0.topic, $0.parts.compactMap { vectors[$0] }) }
    }
}
