import Foundation

/// What Spotlight should know of the library, and what of that it does not know yet. The private books are never in it,
/// not even while they are open.
struct SpotlightPlan: Equatable, Sendable {
    /// Raise it when an item is made otherwise: every book is then handed over again.
    private static let rule = 1

    /// What was handed over: which library, and of each book, by its key, what was said of it.
    struct Known: Codable, Equatable, Sendable {
        let library: String, books: [String: String]
        static let nothing = Known(library: "", books: [:])
    }

    /// The books to hand over, by key.
    let add: Set<String>
    let remove: Set<String>
    /// Another library, or nothing is known for sure: all that Spotlight has goes first.
    let startsAnew: Bool
    let after: Known

    var isEmpty: Bool { add.isEmpty && remove.isEmpty && !startsAnew }

    /// `notes`: of the books with notes whose file is there, which file it is.
    init(books: [Book], hidden: Set<Int64>, notes: [String: String], library: String, known: Known) {
        startsAnew = known.library != library
        let before = startsAnew ? [:] : known.books
        var told: [String: String] = [:]
        for book in books where !hidden.contains(book.id) { told[book.key] = Self.saying(book, notes: notes[book.key]) }
        add = Set(told.filter { before[$0.key] != $0.value }.keys)
        remove = Set(before.keys).subtracting(told.keys)
        after = Known(library: library, books: told)
    }

    /// Short and the same at every launch, which Hasher is not.
    private static func saying(_ book: Book, notes: String?) -> String {
        let all = [String(rule), book.title, book.author, book.topic, book.tags.joined(separator: ","), String(book.pages), notes ?? ""]
        return String(all.joined(separator: "\u{1}").utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }, radix: 36)
    }
}
