import Foundation

/// How the pages of a book are laid out in the reading room.
enum PageLayout: String, CaseIterable, Sendable {
    /// One whole page at a time.
    case one
    /// Two facing pages, as the open book shows them: the cover stands alone.
    case two
    /// The pages in one column, as wide as the room allows.
    case scroll
}

/// Which pages are seen together, and where a step forward or back leads.
enum Spread {
    static func pages(at page: Int, of count: Int, layout: PageLayout) -> ClosedRange<Int> {
        let last = max(count, 1)
        let page = min(max(page, 1), last)
        guard layout == .two, page > 1 else { return page...page }
        let left = page - page % 2
        return left...min(left + 1, last)
    }

    /// The first page of the next or the previous spread; the same spread at either end of the book.
    static func step(from page: Int, by direction: Int, of count: Int, layout: PageLayout) -> Int {
        let shown = pages(at: page, of: count, layout: layout)
        if direction > 0 {
            return shown.upperBound < max(count, 1) ? shown.upperBound + 1 : shown.lowerBound
        }
        return pages(at: shown.lowerBound - 1, of: count, layout: layout).lowerBound
    }
}

/// The page a reader asks for by typing it.
enum PageEntry {
    /// The page meant by what was typed, kept inside the book; nil where no number was typed.
    static func page(typed: String, of count: Int) -> Int? {
        guard count > 0 else { return nil }
        // The first number in what was typed: "p. 69 of 574" asks for page 69.
        let digits = typed.drop { digit($0) == nil }.prefix { digit($0) != nil }.compactMap(digit)
        guard !digits.isEmpty else { return nil }
        // No number is let grow past the book's end, so the longest one typed cannot overflow.
        let number = digits.reduce(0) { min($0 * 10 + $1, count + 1) }
        return min(max(number, 1), count)
    }

    /// A digit in any script; not the characters that stand for larger numbers.
    private static func digit(_ character: Character) -> Int? {
        character.wholeNumberValue.flatMap { (0...9).contains($0) ? $0 : nil }
    }
}
