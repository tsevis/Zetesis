import CoreGraphics

/// Which pages a book shows while it is leafed through, and where its card stands.
enum LeafPlan {
    /// Pages shown: enough to get an idea of the book, few enough to be drawn while it is dragged.
    static let limit = 20
    /// The pointer's way for one page.
    static let stride = 28.0
    /// Between the book and its card.
    private static let gap: CGFloat = 4
    private static let edge: CGFloat = 8

    /// `count` numbers from 0..<total, evenly apart, the first and the last included.
    static func spread(_ total: Int, limit: Int = limit) -> [Int] {
        guard total > limit, limit > 1 else { return Array(0..<max(total, 0)) }
        return (0..<limit).map { $0 * (total - 1) / (limit - 1) }
    }

    /// A drag from the first page turns pages whichever way it goes; after that the other way turns them back.
    static func forward(_ width: Double, turned: Double, before: Double) -> Double {
        turned > 0 || width == 0 ? before : width < 0 ? -1 : 1
    }

    /// Pages turned once the pointer has moved `distance` the forward way.
    static func turned(from start: Double, by distance: Double) -> Double {
        min(max(start + distance / stride, 0), Double(limit - 1))
    }

    /// How far page `leaf` has gone over: 0 lies flat, 1 is out of sight.
    static func lift(of leaf: Int, turned: Double) -> Double { min(max(turned - Double(leaf), 0), 1) }

    /// The card, made smaller where the window is low.
    static func card(_ size: CGSize, in area: CGSize) -> CGSize {
        CGSize(width: size.width, height: min(size.height, max(area.height - 2 * edge, 0)))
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
