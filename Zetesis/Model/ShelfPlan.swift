import Foundation

/// How far the shelves are from the eye: the whole library as tiles, then spines, then covers.
struct ShelfZoom: Hashable, Sendable {
    enum Level: Int, CaseIterable, Sendable {
        case wall, spines, covers

        /// Points per centimetre of book, `depth` of the way into the level.
        fileprivate func scale(_ depth: Double) -> Double {
            switch self {
            case .wall: 0.8 + 0.9 * depth
            case .spines: 4 + 4 * depth
            case .covers: 4.6 + 6 * depth
            }
        }
    }

    /// 0 is farthest, 1 nearest.
    let value: Double
    static let standard = 0.5
    static let step = 1.0 / 9
    /// Where the distance is kept.
    static let key = "shelfZoom"

    var level: Level { Level(rawValue: min(Int(value * 3), 2)) ?? .spines }
    /// How far into the level, 0...1.
    private var depth: Double { min(max(value * 3 - Double(level.rawValue), 0), 1) }

    /// Points per centimetre of book.
    var scale: Double { level.scale(depth) }

    var rowHeight: Double { ShelfPlan.tallest * scale }

    /// How much larger the shelves of this distance are seen from another one.
    /// It grows by what each level grows from its beginning to its end, so that it passes from one to the next without a jump.
    func enlargement(at value: Double) -> Double { ShelfZoom(value: value).size / size }

    private var size: Double {
        Level.allCases.prefix(level.rawValue).reduce(level.scale(depth) / level.scale(0)) { $0 * $1.scale(1) / $1.scale(0) }
    }
}

/// Decides how each book stands: its size, whether it shows its spine or its cover, and what a search does to it.
struct ShelfPlan {
    let zoom: ShelfZoom
    /// Pages found per book; nil when nothing is searched.
    let found: [Int64: Int]?
    /// A shelf of a few books shows their covers, from near and from far.
    var facesOut = false

    /// Taller books are drawn this tall, in centimetres.
    static let tallest = 30.0
    static let pagesPerCentimetre = 130.0
    static let spineWidths = 1.2...6.8
    /// Books a search turns to show their covers.
    static let turned = 24
    /// Above this many books, those without matches close up during a search, so the matches stay near each other.
    static let crowded = 250
    static let closedUp = 2.5

    func sections(_ groups: [(name: String?, books: [Book])], traits: (Book) -> CoverTraits) -> [ShelfSection] {
        let books = groups.flatMap(\.books)
        let turned = turnedBooks(books), isCrowded = books.count > Self.crowded
        return groups.map { group in
            ShelfSection(name: group.name, items: group.books.map { book in
                item(book, traits(book), isTurned: turned.contains(book.id), isCrowded: isCrowded)
            })
        }
    }

    /// The books with the most matching pages.
    private func turnedBooks(_ books: [Book]) -> Set<Int64> {
        guard let found, zoom.level == .spines else { return [] }
        let matching = books.filter { found[$0.id] != nil }
        let best = matching.sorted { (found[$0.id] ?? 0, $1.id) > (found[$1.id] ?? 0, $0.id) }
        return Set(best.prefix(Self.turned).map(\.id))
    }

    /// In centimetres, from its pages.
    static func thickness(of book: Book) -> Double {
        min(max(Double(book.pages) / pagesPerCentimetre, spineWidths.lowerBound), spineWidths.upperBound)
    }

    private func item(_ book: Book, _ traits: CoverTraits, isTurned: Bool, isCrowded: Bool) -> ShelfItem {
        let pages = found?[book.id]
        let standing: ShelfItem.Standing = found == nil ? .idle : pages.map { .match(pages: $0) } ?? .other
        let pose: ShelfItem.Pose = isTurned || facesOut || zoom.level != .spines ? .cover : .spine
        // On the wall every tile is as tall as the row.
        let height = zoom.level == .wall ? zoom.rowHeight
            : min(traits.height ?? CoverTraits.defaultHeight, Self.tallest) * zoom.scale
        let spine = Self.thickness(of: book) * zoom.scale
        let width = pose == .cover ? height * min(max(traits.aspect, 0.5), 1.6)
            : standing == .other && isCrowded ? Self.closedUp : spine
        return ShelfItem(id: book.id, pose: pose, standing: standing, width: width, height: height)
    }

    var layout: ShelfLayout {
        switch zoom.level {
        case .wall: ShelfLayout(spineGap: 2, coverGap: 2, sectionGap: 12, isJustified: false)
        case .spines: ShelfLayout(spineGap: 0.8, coverGap: 10, sectionGap: 26, isJustified: false)
        case .covers: ShelfLayout(spineGap: 20, coverGap: 20, sectionGap: 34, isJustified: true)
        }
    }

    /// The wall goes round the colour wheel, greys last from dark to light.
    static func byColour(_ books: [Book], traits: (Book) -> CoverTraits) -> [Book] {
        let keys = Dictionary(uniqueKeysWithValues: books.map { book in
            let mean = traits(book).mean
            return (book.id, mean.saturation < 0.14 ? 2 + mean.luminance : mean.hue)
        })
        return books.sorted { (keys[$0.id] ?? 0, $0.id) < (keys[$1.id] ?? 0, $1.id) }
    }
}
