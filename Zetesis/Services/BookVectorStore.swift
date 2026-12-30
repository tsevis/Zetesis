import Foundation

/// Reads the vectors the engine keeps for books (EngineSwift/BookVectors.swift): one per book, by book key.
enum BookVectorStore {
    /// The vectors of `books`, as one block whose row ids are book ids.
    static func load(_ database: URL, books: [Book]) throws -> VectorBlock {
        let ids = Dictionary(uniqueKeysWithValues: books.map { ($0.key, $0.id) })
        let db = try SQLiteConnection(readOnly: database)
        var rows: [(id: Int64, blob: [UInt8])] = []
        try db.query("SELECT key, v FROM book_vectors ORDER BY key") { row in
            if let id = ids[row.text(0)] { rows.append((id, row.bytes(1))) }
        }
        return VectorSearch.block(book: 0, stamp: "", rows: rows)
    }
}
