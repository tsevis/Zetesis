import Foundation
import zlib

/// What the report reads in every book: the books it cites, and a sketch of its phrases (scan in Engine/report.py). Both
/// are kept in a small database beside the index, so that later only new or changed books are read.
struct ReportScan {
    typealias Cited = [(page: Int64, citation: Citation)]

    private static let version: Int64 = 2, commitEvery = 50, readers = 4
    /// A book's own files must give so many phrases before its Markdown is left out of its sketch.
    private static let minPhrases = 20

    let home: EngineHome, index: PosixPath
    private(set) var cited: [(book: Int64, rows: Cited)] = [], sketches: [(book: Int64, sketch: [UInt32])] = []

    init(_ books: [ShelfBook], index: PosixPath, home: EngineHome) throws {
        (self.index, self.home) = (index, home)
        let kept = try Self.open(home.citations)
        let known = Dictionary(try kept.run("SELECT id, stamp FROM books").map { ($0[0].integer ?? 0, $0[1].string ?? "") }) { $1 }
        for gone in Set(known.keys).subtracting(books.map(\.id)) { try kept.run("DELETE FROM books WHERE id = ?", [.integer(gone)]) }
        let stale = books.filter { known[$0.id] != $0.textStamp }
        for start in stride(from: 0, to: stale.count, by: Self.commitEvery) {
            let some = Array(stale[start..<min(start + Self.commitEvery, stale.count)]), read = try read(some)
            // An interrupted first reading goes on from here.
            try kept.transaction {
                for book in some { try kept.run("INSERT OR REPLACE INTO books VALUES(?, ?, ?)", [.integer(book.id), .string(book.textStamp), .blob(read[book.id] ?? Data())]) }
            }
        }
        for row in try kept.run("SELECT id, found FROM books") {
            guard let book = row[0].integer, case .blob(let packed) = row[1] else { continue }
            try autoreleasepool {
                let found = try Self.unpacked(packed)
                cited.append((book, found.cited))
                sketches.append((book, found.sketch))
            }
        }
    }

    /// What was read before; a damaged or older file is replaced by an empty one.
    private static func open(_ path: PosixPath) throws -> Database {
        func opened() throws -> Database {
            let db = try Database(path, creating: true)
            if try db.run("PRAGMA user_version").first?.first?.integer != version { try db.script("DROP TABLE IF EXISTS books; PRAGMA user_version = \(version)") }
            try db.script("CREATE TABLE IF NOT EXISTS books(id INTEGER PRIMARY KEY, stamp TEXT, found BLOB)")
            return db
        }
        do {
            return try opened()
        } catch let error as DatabaseError where error.isDamaged {
            for part in ["", "-journal"] { unlink(path.text + part) }
            return try opened()
        }
    }

    // MARK: Reading

    /// Each book as the database keeps it, read by several at once.
    private func read(_ books: [ShelfBook]) throws -> [Int64: Data] {
        let shared = Shared()
        try sideBySide(Array(0..<min(Self.readers, books.count)), atOnce: Self.readers) { reader in
            let db = try Database(index)
            while let n = shared.next(), n < books.count {
                try autoreleasepool { shared.keep(books[n].id, try Self.packed(books[n].id, db)) }
            }
        }
        return shared.read
    }

    private final class Shared: @unchecked Sendable {
        private let lock = NSLock()
        private var given = 0
        private(set) var read: [Int64: Data] = [:]

        func next() -> Int? { lock.withLock { given += 1; return given - 1 } }
        func keep(_ book: Int64, _ data: Data) { lock.withLock { read[book] = data } }
    }

    private static func packed(_ book: Int64, _ db: Database) throws -> Data {
        let ids = IndexSchema.pages(of: book)
        var own = Set<UInt32>(), markdown = Set<UInt32>(), cited: [JSONValue] = []
        for row in try db.run("SELECT id, src, z FROM pages WHERE id BETWEEN ? AND ?", [.integer(ids.lowerBound), .integer(ids.upperBound)]) {
            let text = try IndexedText.letters(row[2]), sketch = BookSketch.page(TitleWords.oneLine(text))
            if row[1].string == "md" { markdown.formUnion(sketch) } else { own.formUnion(sketch) }
            cited += Citation.all(in: text).map { .array([.number(row[0].integer ?? 0)] + $0.fields.map { .letters($0) }) }
        }
        let sketch = BookSketch.trimmed(own.count >= minPhrases ? own : own.union(markdown))
        return PackedText.pack(String(decoding: JSONWriter.write(.array([.array(cited), .array(sketch.map { .number($0) })])), as: UTF8.self), as: .zlib)
    }

    private static func unpacked(_ packed: Data) throws -> (cited: Cited, sketch: [UInt32]) {
        guard let text = PackedText.unpack(packed, as: .zlib), let both = try JSONReader.read(Data(text.utf8)).array, both.count == 2 else { throw IndexedText.Damaged() }
        let cited = (both[0].array ?? []).compactMap { row -> (page: Int64, citation: Citation)? in
            guard let row = row.array, let page = row.first?.integer, let citation = Citation(fields: row.dropFirst().map { ($0.string ?? "").letters }) else { return nil }
            return (page, citation)
        }
        return (cited, (both[1].array ?? []).compactMap { $0.integer.map { UInt32(truncatingIfNeeded: $0) } })
    }
}

private extension Citation {
    var fields: [Letters] { [surname, author, title, place, publisher, year] }

    init?(fields: [Letters]) {
        guard fields.count == 6 else { return nil }
        self.init(surname: fields[0], author: fields[1], title: fields[2], place: fields[3], publisher: fields[4], year: fields[5])
    }
}
