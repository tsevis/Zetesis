import Foundation

/// Keeps the library's index in step with the inventory, the topics and the text cache (Engine/build_index.py). A book
/// is written again only when its text, its files or its topic changed; a full build writes a new file and points to it.
enum IndexBuild {
    typealias Place = (id: Int64, added: DatabaseValue)
    typealias Kept = [ExactText: Place]

    /// Books per transaction; readers see progress as it is committed.
    private static let perTransaction = 50

    /// Returns how many books were written.
    static func run(home: EngineHome, full: Bool) throws -> Int {
        let books = try IndexedBook.all(home: home)
        try home.supportFolder.makeFolder()
        let current = try IndexFile.current(home: home)
        guard let current, try !full && IndexFile.version(of: current) == IndexSchema.version else {
            return try buildFresh(books, previous: current, home: home)
        }
        let db = try open(current)
        let written = try sync(db, books, kept: [:], home: home)
        finish(db)
        // The app finds the index only through the pointer.
        if IndexFile.pointed(home: home) != current.name { try IndexFile.point(to: current, home: home) }
        return written
    }

    static func open(_ path: PosixPath, creating: Bool = false) throws -> Database {
        let db = try Database(path, creating: creating)
        try db.run("PRAGMA journal_mode=WAL")
        try db.script(IndexSchema.vectors)  // indexes made before search by meaning
        return db
    }

    /// Gives the WAL back: the app keeps the index open, so closing alone leaves it at its largest size. When the app is
    /// in the middle of a query, the next update tries again.
    static func finish(_ db: Database) { _ = try? db.run("PRAGMA wal_checkpoint(TRUNCATE)") }

    private static func buildFresh(_ books: [IndexedBook], previous: PosixPath?, home: EngineHome) throws -> Int {
        // Looked at before anything is written: an index that cannot be read now is not to be replaced.
        let kept = try previous.map(IndexFile.ids) ?? [:]
        let carriesVectors = try previous.map(IndexFile.version) == IndexSchema.version
        if let previous, !carriesVectors, try IndexFile.version(of: previous) > 0 {
            // The new index is made from the books, not from this one: without the copy the work goes on.
            do { try IndexCare(home: home).keepBeforeChange(previous) } catch {
                Journal(home: home).note("the index could not be copied before its change: \(error.localizedDescription)")
            }
        }
        let path = IndexFile.new(home: home)
        for leftover in ["", "-wal", "-shm"] { unlink(path.text + leftover) }
        let db = try open(path, creating: true)
        try db.script(IndexSchema.tables)
        // Books keep their ids; new ones are numbered after them.
        let ordered = books.enumerated().sorted { a, b in
            (kept[a.element.key]?.id ?? .max, a.offset) < (kept[b.element.key]?.id ?? .max, b.offset)
        }.map(\.element)
        let written = try sync(db, ordered, kept: kept, home: home)
        if carriesVectors, let previous {
            // From a damaged index what can be read is carried; the pages of the rest are described again.
            do { try carryVectors(db, from: previous) } catch let error as DatabaseError where error.isDamaged {
                Journal(home: home).note("the vectors of the damaged index could not be carried over")
            }
        }
        // Set last: a rebuild stopped half-way leaves a file of version 0, never taken for an index.
        try db.script("PRAGMA user_version = \(IndexSchema.version)")
        try db.run("INSERT INTO pages_fts(pages_fts) VALUES('optimize')")
        finish(db)
        try IndexFile.point(to: path, home: home)
        return written
    }

    // MARK: Books

    private struct Known { let id: Int64, stamp: DatabaseValue, fields: [DatabaseValue] }

    private static func sync(_ db: Database, _ books: [IndexedBook], kept: Kept, home: EngineHome) throws -> Int {
        let rows = try db.run("SELECT key, id, text_stamp, \(IndexSchema.bookFields.joined(separator: ", ")) FROM books")
        var known = Dictionary(uniqueKeysWithValues: rows.compactMap { row -> (ExactText, Known)? in
            guard let key = row[0].string, let id = row[1].integer else { return nil }
            return (ExactText(key), Known(id: id, stamp: row[2], fields: Array(row[3...])))
        })
        var stale: [(book: IndexedBook, cache: TextCache, stamp: DatabaseValue, known: Known?)] = []
        for book in books {
            let cache = TextCache(key: book.key, home: home), stamp = DatabaseValue.string(cache.stamp), row = known.removeValue(forKey: book.key)
            if row?.stamp != stamp || row?.fields != book.fields { stale.append((book, cache, stamp, row)) }
        }
        for start in stride(from: 0, to: stale.count, by: perTransaction) {
            try db.transaction {
                for (book, cache, stamp, row) in stale[start..<min(start + perTransaction, stale.count)] {
                    try autoreleasepool {
                        if let row { try update(db, row, book, cache, stamp) } else { try add(db, book, cache, stamp, kept[book.key], home) }
                    }
                }
            }
        }
        try db.transaction {
            for gone in known.values {
                try deletePages(db, of: gone.id)
                try db.run("DELETE FROM books WHERE id = ?", [.integer(gone.id)])
            }
            try db.run("INSERT OR REPLACE INTO info VALUES('updated', ?)", [.real(Date().timeIntervalSince1970)])
            try db.run("INSERT OR REPLACE INTO info VALUES('library', ?)", [.string(home.library.text)])
        }
        return stale.count + known.count
    }

    private static func add(_ db: Database, _ book: IndexedBook, _ cache: TextCache, _ stamp: DatabaseValue, _ kept: Place?, _ home: EngineHome) throws {
        let pages = try book.pages(cache), fields = IndexSchema.bookFields
        try db.run("INSERT INTO books(id, key, \(fields.joined(separator: ", ")), pages, added, text_stamp) VALUES(?, ?\(String(repeating: ", ?", count: fields.count + 3)))",
                   [kept.map { .integer($0.id) } ?? .null, .text(book.key)] + book.fields
                       + [.integer(Int64(pages.count)), kept?.added ?? .real(book.firstSeen(home.folders)), stamp])
        try insert(db, pages, of: db.lastID)
    }

    private static func update(_ db: Database, _ known: Known, _ book: IndexedBook, _ cache: TextCache, _ stamp: DatabaseValue) throws {
        if known.fields != book.fields {
            let sets = IndexSchema.bookFields.map { "\($0) = ?" }.joined(separator: ", ")
            try db.run("UPDATE books SET \(sets) WHERE id = ?", book.fields + [.integer(known.id)])
        }
        guard known.stamp != stamp else { return }
        let pages = try book.pages(cache)
        try deletePages(db, of: known.id)
        try insert(db, pages, of: known.id)
        try db.run("UPDATE books SET pages = ?, text_stamp = ? WHERE id = ?", [.integer(Int64(pages.count)), stamp, .integer(known.id)])
    }

    // MARK: Pages

    private static func insert(_ db: Database, _ pages: [IndexedPage], of book: Int64) throws {
        let first = IndexSchema.pages(of: book).lowerBound
        for (n, page) in pages.enumerated() {
            let id = DatabaseValue.integer(first + Int64(n))
            let images = page.images.isEmpty ? nil : String(decoding: JSONWriter.write(.strings(page.images)), as: UTF8.self)
            try db.run("INSERT INTO pages(id, src, page, images, z) VALUES(?,?,?,?,?)",
                       [id, .string(page.source), .integer(min(page.page, Int64(IndexSchema.maxPages))), .string(images), .blob(PackedText.pack(page.text))])
            try db.run("INSERT INTO pages_fts(rowid, text) VALUES(?,?)", [id, .string(page.text.folded)])
        }
    }

    private static func deletePages(_ db: Database, of book: Int64) throws {
        let ids = IndexSchema.pages(of: book), range: [DatabaseValue] = [.integer(ids.lowerBound), .integer(ids.upperBound)]
        // The words must be given back exactly as they were put in.
        try db.run("INSERT INTO pages_fts(pages_fts, rowid, text) SELECT 'delete', id, fold(unz(z)) FROM pages WHERE id BETWEEN ? AND ?", range)
        try db.run("DELETE FROM pages WHERE id BETWEEN ? AND ?", range)
        try db.run("DELETE FROM vectors WHERE id BETWEEN ? AND ?", range)
        // The app keeps a book's vectors for as long as its embedded row stays (Zetesis/Services/VectorStore).
        try db.run("DELETE FROM embedded WHERE book = ?", [.integer(book)])
    }

    /// Copies the page vectors of books whose text is unchanged. Only from an index of this version: another may number
    /// the pages differently.
    private static func carryVectors(_ db: Database, from previous: PosixPath) throws {
        try db.run("ATTACH DATABASE ? AS old", [.string(previous.text)])
        defer { _ = try? db.script("DETACH DATABASE old") }
        let tables = try db.run("SELECT name FROM old.sqlite_master WHERE type = 'table' AND name IN ('vectors', 'embedded')")
        guard tables.count == 2 else { return }
        try db.transaction {
            try db.run("INSERT INTO embedded SELECT e.book, e.stamp, e.model FROM old.embedded e JOIN books b ON b.id = e.book AND b.text_stamp = e.stamp")
            try db.run("INSERT INTO vectors SELECT v.id, v.v FROM old.vectors v WHERE v.id >> \(IndexSchema.pageBits) IN (SELECT book FROM embedded)")
        }
    }
}
