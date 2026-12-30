import Foundation

/// The books that are shown only after the password. It is one for all the libraries: it holds in whichever a book is found.
struct PrivateCollection: Codable, Equatable, Sendable {
    /// A book by its file and by its name: a file that is moved, or a second copy, must not show it again.
    struct Entry: Codable, Hashable, Sendable {
        let key: String, title: String, author: String

        init(_ book: Book) { (key, title, author) = (book.key, book.title, book.author) }

        /// Without an author a title says too little: "Diary" may be anyone's.
        var name: String? { author.isEmpty || title.isEmpty ? nil : title.lowercased() + "\n" + author.lowercased() }
    }

    let entries: Set<Entry>

    init(_ entries: Set<Entry> = []) { self.entries = entries }

    var isEmpty: Bool { entries.isEmpty }

    /// Which of the books are in it.
    func ids(among books: some Sequence<Book>) -> Set<Int64> {
        guard !isEmpty else { return [] }
        let keys = Set(entries.map(\.key)), names = Set(entries.compactMap(\.name))
        return Set(books.filter { book in
            keys.contains(book.key) || Entry(book).name.map(names.contains) ?? false
        }.map(\.id))
    }

    func adding(_ books: [Book]) -> PrivateCollection { PrivateCollection(entries.union(books.map(Entry.init))) }

    /// Without the books, and without whatever else would hold them: their copies and the places their files had before.
    func removing(_ books: [Book]) -> PrivateCollection {
        let gone = books.map(Entry.init), keys = Set(gone.map(\.key)), names = Set(gone.compactMap(\.name))
        return PrivateCollection(entries.filter { !keys.contains($0.key) && !($0.name.map(names.contains) ?? false) })
    }
}
