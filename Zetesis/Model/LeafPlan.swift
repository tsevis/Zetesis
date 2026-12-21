import CoreGraphics

/// Which pages a book shows while it is leafed through, and where its card stands.
enum LeafPlan {
    /// Pages shown: enough to get an idea of the book, few enough to draw while the pointer waits.
    static let limit = 12
    /// Between the book and its card. Narrow, so the pointer reaches the card without leaving both.
    private static let gap: CGFloat = 4
    private static let edge: CGFloat = 8

    /// `count` numbers from 0..<total, evenly apart, the first and the last included.
    static func spread(_ total: Int, limit: Int = limit) -> [Int] {
        guard total > limit, limit > 1 else { return Array(0..<max(total, 0)) }
        return (0..<limit).map { $0 * (total - 1) / (limit - 1) }
    }

    /// The leaf under the pointer: the card's left edge is the first page, its right edge the last.
    static func leaf(at fraction: Double, of count: Int) -> Int {
        min(max(Int(fraction * Double(count)), 0), max(count - 1, 0))
    }

    /// Beside the book, on the right if there is room; a wide row has its card under it, or above.
    static func origin(of card: CGSize, beside book: CGRect, in area: CGSize) -> CGPoint {
        func clamped(_ at: CGFloat, _ length: CGFloat, _ room: CGFloat) -> CGFloat {
            max(min(at, room - length - edge), edge)
        }
        let y = clamped(book.midY - card.height / 2, card.height, area.height)
        if book.maxX + gap + card.width + edge <= area.width { return CGPoint(x: book.maxX + gap, y: y) }
        if book.minX - gap - card.width >= edge { return CGPoint(x: book.minX - gap - card.width, y: y) }
        let isUnder = book.maxY + gap + card.height + edge <= area.height
        return CGPoint(x: clamped(book.midX - card.width / 2, card.width, area.width),
                       y: clamped(isUnder ? book.maxY + gap : book.minY - gap - card.height, card.height, area.height))
    }
}
