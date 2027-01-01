import Foundation

/// Looks for one book of the library to put somewhere, by what it is called and by what is in it.
enum BookFinder {
    struct Found: Equatable {
        /// By title or author, in the order of the books.
        var named: [Book] = []
        /// Only their pages have the words, the likeliest first.
        var inside: [Book] = []
    }

    /// - Parameters:
    ///   - books: those that may be chosen; all of them are shown while nothing is written.
    ///   - pages: the books of the whole index whose pages have the words, the likeliest first.
    static func find(_ text: String, in books: [Book], pages: [Int64] = []) -> Found {
        let words = text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return Found(named: books) }
        let named = books.filter { book in
            words.allSatisfy { book.title.localizedStandardContains($0) || book.author.localizedStandardContains($0) }
        }
        let known = Set(named.map(\.id)), others = Dictionary(books.map { ($0.id, $0) }) { first, _ in first }
        return Found(named: named, inside: pages.filter { !known.contains($0) }.compactMap { others[$0] })
    }
}
