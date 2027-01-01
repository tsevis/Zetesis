import Foundation

/// The private collection and its password, kept together: neither can be lost without the other.
struct PrivateVault: Codable, Equatable, Sendable {
    var password: PrivatePassword?
    var collection = PrivateCollection()
    /// The state of the library in which files that left their place were last looked for (PrivateTrail).
    var looked: String?
}

/// The books that are shown only after the password. It is one for all the libraries: it holds in whichever a book is found.
struct PrivateCollection: Codable, Equatable, Sendable {
    /// A book by its place, its name and its files: one that is moved or renamed, or a second copy, must not show it again.
    struct Entry: Codable, Hashable, Sendable {
        let key: String, title: String, author: String
        /// The library it was in; nil when an earlier version put it here.
        let library: String?
        let marks: [FileMark]?

        init(_ book: Book, in library: String, marks: [FileMark]? = nil) {
            (key, title, author, self.library, self.marks) = (book.key, book.title, book.author, library, marks)
        }

        fileprivate init(_ entry: Entry, in library: String, marks: [FileMark]) {
            (key, title, author, self.library, self.marks) = (entry.key, entry.title, entry.author, library, marks)
        }

        /// Without an author a title says too little: "Diary" may be anyone's.
        var name: String? { PrivateCollection.name(title, by: author) }
        /// What stays of such a book when its file is moved, where it is not known what the file holds: a namesake of other
        /// content is another book.
        fileprivate var file: String? { marks == nil ? PrivateCollection.file(key, title, by: author) : nil }
        fileprivate func isOf(_ library: String) -> Bool { self.library == nil || self.library == library }
    }

    let entries: Set<Entry>

    init(_ entries: Set<Entry> = []) { self.entries = entries }

    var isEmpty: Bool { entries.isEmpty }

    private static func name(_ title: String, by author: String) -> String? {
        author.isEmpty || title.isEmpty ? nil : title.lowercased() + "\n" + author.lowercased()
    }

    private static func file(_ key: String, _ title: String, by author: String) -> String? {
        author.isEmpty ? (key as NSString).lastPathComponent + "\n" + title : nil
    }

    /// Those whose place in this library is empty.
    func lost(among books: some Sequence<Book>) -> [Entry] {
        let here = Set(books.map(\.key))
        return entries.filter { !here.contains($0.key) }
    }

    /// Which of the books are in it; `books` are all that the library has. One without an author is known by its place, and
    /// once nothing is there, by the name of its file.
    func ids(among books: [Book], in library: String) -> Set<Int64> {
        guard !isEmpty else { return [] }
        let keys = Set(entries.map(\.key)), names = Set(entries.compactMap(\.name))
        let files = Set(lost(among: books).filter { $0.isOf(library) }.compactMap(\.file))
        return Set(books.filter { book in
            keys.contains(book.key) || Self.name(book.title, by: book.author).map(names.contains) ?? false
                || Self.file(book.key, book.title, by: book.author).map(files.contains) ?? false
        }.map(\.id))
    }

    func adding(_ books: [Book], in library: String) -> PrivateCollection {
        PrivateCollection(entries.union(books.map { Entry($0, in: library) }))
    }

    /// With the places its books have now. `found` are books known by their files (PrivateTrail).
    func following(_ books: [Book], in library: String, found: [Int64: [FileMark]]) -> PrivateCollection {
        guard !isEmpty else { return self }
        let hidden = ids(among: books, in: library).union(found.keys), known = Set(entries.map(\.key))
        let new = books.filter { hidden.contains($0.id) && !known.contains($0.key) }.map { Entry($0, in: library, marks: found[$0.id]) }
        guard !new.isEmpty else { return self }
        // Its old place would go on hiding whatever has its file's name. One with an author stays: it knows the copies.
        let files = Set(new.compactMap { Self.file($0.key, $0.title, by: $0.author) }), marks = Set(new.flatMap { $0.marks ?? [] })
        let left = lost(among: books).filter { entry in
            entry.name == nil && entry.isOf(library)
                && (entry.file.map(files.contains) ?? false || !marks.isDisjoint(with: entry.marks ?? []))
        }
        return PrivateCollection(entries.subtracting(left).union(new))
    }

    /// With what the files at these places hold now.
    func marked(_ marks: [String: [FileMark]], in library: String) -> PrivateCollection {
        PrivateCollection(Set(entries.map { entry in
            guard entry.isOf(library), let its = marks[entry.key], its != entry.marks else { return entry }
            return Entry(entry, in: library, marks: its)
        }))
    }

    /// Without the books, and without whatever else would hold them: their copies and the places their files had before.
    func removing(_ books: [Book], among all: [Book], in library: String) -> PrivateCollection {
        let keys = Set(books.map(\.key)), names = Set(books.compactMap { Self.name($0.title, by: $0.author) })
        let files = Set(books.compactMap { Self.file($0.key, $0.title, by: $0.author) })
        let marks = Set(entries.filter { keys.contains($0.key) }.flatMap { $0.marks ?? [] })
        let before = lost(among: all).filter { entry in
            entry.isOf(library) && entry.file.map(files.contains) ?? false || !marks.isDisjoint(with: entry.marks ?? [])
        }
        return PrivateCollection(entries.subtracting(before).filter { !keys.contains($0.key) && !($0.name.map(names.contains) ?? false) })
    }
}
