import CoreGraphics

/// Which pages a book shows while it is leafed through, and where it opens.
enum LeafPlan {
    /// Pages shown: enough to get an idea of the book, few enough to be drawn while it is dragged.
    static let limit = 30
    /// The pointer's way for one sheet.
    static let stride = 26.0
    /// The least height of an open book, where the shelf has room for it.
    private static let readable: CGFloat = 230
    private static let edge: CGFloat = 6

    /// `count` numbers from 0..<total, evenly apart, the first and the last included.
    static func spread(_ total: Int, limit: Int = limit) -> [Int] {
        guard total > limit, limit > 1 else { return Array(0..<max(total, 0)) }
        return (0..<limit).map { $0 * (total - 1) / (limit - 1) }
    }

    /// A drag from the first page turns pages whichever way it goes; after that the other way turns them back.
    static func forward(_ width: Double, turned: Double, before: Double) -> Double {
        turned > 0 || width == 0 ? before : width < 0 ? -1 : 1
    }

    /// Sheets turned once the pointer has moved `distance` the forward way.
    static func turned(from start: Double, by distance: Double) -> Double {
        min(max(start + distance / stride, 0), Double(limit) / 2)
    }

    /// Sheets turned after `sheets` more, or fewer, one whole sheet at a time.
    static func turned(from start: Double, sheets: Int) -> Double {
        min(max((sheets > 0 ? start.rounded(.down) : start.rounded(.up)) + Double(sheets), 0), Double(limit) / 2)
    }

    // A sheet has a page on each side. The first is the cover: its back is the first page shown.

    /// The page on the front of a sheet; the cover's is none.
    static func front(of sheet: Int) -> Int { 2 * sheet - 1 }
    static func back(of sheet: Int) -> Int { 2 * sheet }

    /// Sheets that can be turned with this many pages drawn. Until all are, not one whose next page is missing.
    static func sheets(_ pages: Int, isWhole: Bool) -> Int { (pages + (isWhole ? 1 : 0)) / 2 }

    /// The open book: one page's size, its top, and the fold, which moves only as far as the left page needs room.
    struct Stand: Equatable {
        let page: CGSize
        let top, closedFold, openFold: CGFloat
    }

    /// Where a book opens: on its ledge and at its left edge, no smaller than can be seen.
    static func stand(_ book: CGRect, aspect: CGFloat, isOnLedge: Bool, in area: CGSize) -> Stand {
        let room = isOnLedge ? book.maxY - edge : area.height - 2 * edge
        let height = max(min(readable, room), book.height), width = height * min(max(aspect, 0.5), 1.6)
        let top = isOnLedge ? book.maxY - height : max(min(book.maxY - height, area.height - edge - height), edge)
        let last = area.width - edge - width
        return Stand(page: CGSize(width: width, height: height), top: top, closedFold: min(book.minX, last),
                     openFold: max(min(book.minX, last), edge + width))
    }
}
