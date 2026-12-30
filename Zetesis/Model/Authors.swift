import Foundation

/// Who wrote what: every person the books name, with all their books, however each book spells the name.
struct Authors: Sendable {
    private let names: [String: String]
    private let books: [String: Set<Int64>]

    init(_ books: [Book]) {
        let entries = books.flatMap { book in Bonds.people(in: book.author).map { (person: $0, book: book.id) } }
        names = Dictionary(entries.map { ($0.person.key, $0.person.name) }) { first, _ in first }
        self.books = Dictionary(grouping: entries, by: \.person.key).mapValues { Set($0.map(\.book)) }
    }

    /// Everybody, by their keys.
    var everyone: some Collection<String> { books.keys }
    func books(by key: String) -> Set<Int64> { books[key] ?? [] }

    /// The name as it was first met, for the key of a `Bonds.Person`.
    func name(of key: String) -> String { names[key] ?? key }
    func wrote(_ key: String, _ book: Int64) -> Bool { books[key]?.contains(book) ?? false }
}
