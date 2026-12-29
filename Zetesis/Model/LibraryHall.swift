import CoreGraphics

/// The measures of the photographed libraries, in centimetres: the same as in Scripts/art/spaces/hallparts.py,
/// so that the books stand on the boards of the pictures.
enum HallPlan {
    /// From the middle of one upright to the next, and from one floor to the one above.
    static let bay = 100.0, storey = 270.0
    static let post = 4.0
    /// The lowest board over its floor, and from one board to the next.
    static let shelf = 50.0, step = 36.0, shelves = 5
    /// The picture of a library joins itself on every side after so many bays.
    static let baysInPicture = 2

    /// The shelves of a bay, from its corner: what the light on the books is a picture of.
    static let books = CGRect(x: post, y: storey - shelf - step * Double(shelves), width: bay - 2 * post, height: step * Double(shelves))
}

/// The whole library as a wall of bays, storey over storey, without end. A topic takes as many bays as its books need,
/// one after the other; the bays after the last stay empty.
struct LibraryHall: Equatable, Sendable {
    /// A book's size in centimetres.
    struct Volume: Equatable, Sendable {
        let id: Int64, width: Double, height: Double
    }

    struct Topic: Equatable, Sendable {
        let name: String, volumes: [Volume]
    }

    struct Place: Equatable, Sendable {
        let id: Int64, frame: CGRect
    }

    /// One bay with its books, all in the measures of the whole wall.
    struct Bay: Equatable, Sendable {
        let column: Int, row: Int, books: [Place]
        var frame: CGRect { LibraryHall.frame(column: column, row: row, bays: 1) }

        /// The same bay with its books moved from its own corner to where it stands.
        fileprivate var inPlace: Bay {
            Bay(column: column, row: row, books: books.map { Place(id: $0.id, frame: $0.frame.offsetBy(dx: frame.minX, dy: frame.minY)) })
        }
    }

    /// The bays of a topic that stand side by side. A topic longer than the wall goes on in the storey below.
    struct Run: Equatable, Sendable, Identifiable {
        let topic: String, bays: [Bay], isFirst: Bool
        var id: String { "\(topic)/\(bays.first?.row ?? 0)" }
        var frame: CGRect { bays.reduce(CGRect.null) { $0.union($1.frame) } }

        func book(at point: CGPoint) -> Place? {
            bays.first { $0.frame.contains(point) }?.books.first { $0.frame.insetBy(dx: -0.1, dy: -2).contains(point) }
        }
    }

    let runs: [Run]
    /// How many books each topic has.
    let counts: [String: Int]
    let columns: Int, rows: Int

    /// The books keep clear of the uprights' mouldings.
    private static let padding = 1.7, gap = 0.12

    var bounds: CGRect { Self.frame(column: 0, row: 0, bays: max(columns, 1)).union(Self.frame(column: 0, row: max(rows, 1) - 1, bays: 1)) }
    var bays: [Bay] { runs.flatMap(\.bays) }

    /// The middle of the book that is nearest to a place on the wall.
    func books(nearest place: CGPoint) -> CGPoint? {
        bays.flatMap(\.books).map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
            .min { hypot($0.x - place.x, $0.y - place.y) < hypot($1.x - place.x, $1.y - place.y) }
    }

    /// - Parameter window: the wall is made as broad as lets all of it be seen largest in a window of this shape.
    init(_ topics: [Topic], in window: CGSize) {
        let filled = topics.map { (name: $0.name, bays: Self.shelved($0.volumes)) }
        let broad = Self.breadth(filled.map(\.bays.count), in: window)
        let runs = zip(filled, Self.runs(filled.map(\.bays.count), broad: broad)).flatMap { topic, runs in
            runs.enumerated().map { n, run in
                Run(topic: topic.name, bays: run.bays.map { Bay(column: run.column + $0 - run.bays.lowerBound, row: run.row, books: topic.bays[$0]) }
                    .map(\.inPlace), isFirst: n == 0)
            }
        }
        self.runs = runs
        counts = Dictionary(topics.map { ($0.name, $0.volumes.count) }) { first, _ in first }
        columns = runs.compactMap { $0.bays.last?.column }.max().map { $0 + 1 } ?? 0
        rows = runs.compactMap { $0.bays.last?.row }.max().map { $0 + 1 } ?? 0
    }

    // MARK: - Setting out

    /// Which bays of a topic stand in a storey, and from which column on.
    private struct Stretch {
        let row: Int, column: Int, bays: Range<Int>
    }

    /// As many bays side by side as show the whole wall largest.
    private static func breadth(_ counts: [Int], in window: CGSize) -> Int {
        func scale(_ broad: Int) -> Double {
            let rows = (runs(counts, broad: broad).last?.last?.row ?? 0) + 1
            return min(window.width / (Double(broad) * HallPlan.bay), window.height / (Double(rows) * HallPlan.storey))
        }
        return (1...max(counts.reduce(0, +), 1)).max { scale($0) < scale($1) } ?? 1
    }

    /// A topic that fits in a storey is not parted; a longer one begins at the left and goes on below.
    private static func runs(_ counts: [Int], broad: Int) -> [[Stretch]] {
        var row = 0, column = 0
        return counts.map { count in
            if column > 0, count > broad - column { (row, column) = (row + 1, 0) }
            var stretches: [Stretch] = [], done = 0
            while done < count {
                if column == broad { (row, column) = (row + 1, 0) }
                let some = min(count - done, broad - column)
                stretches.append(Stretch(row: row, column: column, bays: done..<done + some))
                (done, column) = (done + some, column + some)
            }
            return stretches
        }
    }

    /// A topic's books bay by bay, each filled from its highest shelf down; measured from the bay's own corner.
    /// A topic without books has a bay too.
    private static func shelved(_ volumes: [Volume]) -> [[Place]] {
        let start = HallPlan.post + padding, end = HallPlan.bay - HallPlan.post - padding
        var bays: [[Place]] = [[]], shelf = 0, x = start
        for volume in volumes {
            if x + volume.width > end {
                (shelf, x) = (shelf + 1, start)
                if shelf == HallPlan.shelves {
                    bays.append([])
                    shelf = 0
                }
            }
            let board = HallPlan.books.minY + Double(shelf + 1) * HallPlan.step, tall = min(volume.height, ShelfPlan.tallest)
            bays[bays.count - 1].append(Place(id: volume.id, frame: CGRect(x: x, y: board - tall, width: volume.width, height: tall)))
            x += volume.width + gap
        }
        // A few books stand at the height of the eyes, and not over it.
        guard bays.count == 1, shelf <= HallPlan.shelves - 3 else { return bays }
        return bays.map { $0.map { Place(id: $0.id, frame: $0.frame.offsetBy(dx: 0, dy: HallPlan.step)) } }
    }

    static func frame(column: Int, row: Int, bays: Int) -> CGRect {
        CGRect(x: Double(column) * HallPlan.bay, y: Double(row) * HallPlan.storey, width: Double(bays) * HallPlan.bay, height: HallPlan.storey)
    }
}
