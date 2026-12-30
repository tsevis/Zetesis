import Foundation
import NaturalLanguage

/// In which language a book is written, by a vote of some of its pages. Quotations and bibliographies are in other
/// languages, and a badly read page looks like any language at all: neither may decide alone.
enum BookLanguage {
    /// Pages asked at first, and where those say too little.
    private static let few = 12, many = 48
    /// Votes a language needs, unless the book has fewer pages than that.
    private static let enough = 3
    /// The title is short but seldom in another language: it counts as two pages.
    private static let titleVotes = 2
    /// Fewer letters than these say nothing sure.
    private static let lettersOfPage = 80, lettersOfTitle = 20
    private static let sure = 0.8

    /// The code of the language, or nothing when it cannot be told.
    /// - Parameter sample: the text of so many pages from all over the book, or of all where it has fewer.
    static func of(title: String, sample: (Int) throws -> [String]) rethrows -> String {
        let spoken = language(of: title, atLeast: lettersOfTitle)
        let pages = try sample(few)
        let found = winner(pages, title: spoken)
        guard found.isEmpty, pages.count >= few else { return found }
        return winner(try sample(many), title: spoken)
    }

    /// The rows of `count` pages between two rows, evenly apart and away from the covers.
    static func places(_ count: Int, from first: Int64, to last: Int64) -> [Int64] {
        let pages = last - first + 1
        guard pages > Int64(count) else { return Array(first...last) }
        return (1...Int64(count)).map { first + $0 * pages / Int64(count + 1) }
    }

    private static func winner(_ pages: [String], title: String?) -> String {
        var votes = pages.compactMap { language(of: $0, atLeast: lettersOfPage) }.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        // A title alone says nothing of a book without words.
        guard !votes.isEmpty else { return "" }
        if let title { votes[title, default: 0] += titleVotes }
        let order = votes.sorted { ($0.value, $0.key == title ? 1 : 0, $1.key) > ($1.value, $1.key == title ? 1 : 0, $0.key) }
        guard let best = order.first, best.value >= min(enough, pages.count) else { return "" }
        return best.key
    }

    private static func language(of text: String, atLeast letters: Int) -> String? {
        let written = text.filter(\.isLetter)
        // A sign of Chinese or Japanese says as much as several letters.
        guard written.reduce(0, { $0 + ($1.unicodeScalars.first.map { $0.value >= 0x2E80 } == true ? 4 : 1) }) >= letters else { return nil }
        if written.count(where: SentenceCut.isGreek) * 2 > written.count { return "el" }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value >= sure else { return nil }
        return SpokenLanguage.code(best.key.rawValue)
    }
}
