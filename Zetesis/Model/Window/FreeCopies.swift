import Foundation

/// Which of the books the library lacks can be had for free: scans of the Internet Archive whose rights have ended.
enum FreeCopies {
    /// Books asked about in one question.
    static let atOnce = 20
    private static let articles: Set = ["the", "a", "an", "la", "le", "les", "die", "der", "das", "il", "el", "l’", "l'"]

    /// A book with nobody's name on it would bring anything that has the same title.
    static func questions(about books: [WindowBook], on date: Date) -> [URL] {
        let known = books.filter { !$0.surname.isEmpty && !$0.mainTitle.isEmpty }
        return stride(from: 0, to: known.count, by: atOnce).compactMap { start in
            InternetArchive.search(for: Array(known[start..<min(start + atOnce, known.count)]), on: date)
        }
    }

    /// For each book the first scan that is of the same work, by the book's id.
    static func copies(of books: [WindowBook], among scans: [WindowBook]) -> [String: WindowBook] {
        let byName = Dictionary(grouping: scans) { WindowBook.plain($0.surname) }
        return books.reduce(into: [:]) { copies, book in
            let name = WindowBook.plain(book.surname)
            guard !name.isEmpty else { return }
            copies[book.id] = byName[name]?.first { isSame(book, $0) }
        }
    }

    /// One title begins with the other: what follows is a subtitle or an edition. "Capital" alone is not enough for
    /// "Capital, vol. 2" where the whole title is known to go on otherwise.
    private static func isSame(_ book: WindowBook, _ scan: WindowBook) -> Bool {
        let one = plainTitle(book.title), two = plainTitle(scan.title)
        return !one.isEmpty && !two.isEmpty && (one.hasPrefix(two) || two.hasPrefix(one))
    }

    private static func plainTitle(_ title: String) -> String {
        let words = title.split(separator: " ")
        let bare = words.count > 1 && articles.contains(words[0].lowercased()) ? words.dropFirst() : words[...]
        return WindowBook.plain(bare.joined(separator: " "))
    }
}
