import CoreGraphics
import Foundation
import Observation

/// The book being leafed through where it stands: dragging across it opens it, and its pages turn with the pointer.
@MainActor @Observable
final class LeafDesk {
    nonisolated static let space = "leaves"
    /// A press that moves less than this is a click.
    static let slack = 4.0

    struct Place {
        /// In the coordinate space of the shelves.
        var frame = CGRect.zero
        var isSpine = false
        /// Tiles on the wall stand on nothing.
        var isOnLedge = true
    }

    private(set) var book: Book?
    private(set) var place = Place()
    private(set) var leaves: [Leaf] = []
    private(set) var isCollecting = false
    /// ⌥ is held: a drag carries the book to a topic instead.
    var isFiling = false

    /// How many sheets the pointer has turned; between two whole numbers one is on its way over.
    private var wanted = 0.0
    /// The way that turns them forward: the way the book was first dragged.
    @ObservationIgnored private var forward = -1.0
    /// The drag going on: where it began, and the sheets turned by then.
    @ObservationIgnored private var hold: (point: CGPoint, turned: Double)?
    @ObservationIgnored private var collecting: Task<Void, Never>?

    /// Of a page of text; more does not fit it.
    private static let characters = 1400

    /// Sheets turned, as far as pages are drawn: the rest of the way is made up when they are.
    var turned: Double { min(wanted, Double(LeafPlan.sheets(leaves.count, isWhole: !isCollecting))) }
    var isHeld: Bool { hold != nil }

    /// The page on the right, or on the left where the book ends; nil while it is closed.
    var page: Int? {
        let sheets = Int(turned.rounded())
        return (leaf(LeafPlan.front(of: sheets)) ?? leaf(LeafPlan.back(of: sheets - 1)))?.page
    }

    func leaf(_ index: Int) -> Leaf? { leaves.indices.contains(index) ? leaves[index] : nil }

    /// Across a book on its shelf, or across the open one.
    func drag(from start: CGPoint, by width: Double, over book: Book, at place: Place? = nil, model: LibraryModel) {
        if self.book?.id != book.id { open(book, at: place ?? Place(), model: model) }
        if hold?.point != start {
            forward = LeafPlan.forward(width, turned: turned, before: forward)
            hold = (start, turned)
        }
        wanted = LeafPlan.turned(from: hold?.turned ?? 0, by: width * forward)
    }

    /// A sheet let go halfway falls to the nearer side.
    func letGo() {
        hold = nil
        wanted = wanted.rounded()
    }

    func close() {
        collecting?.cancel()
        (book, leaves, wanted, hold, isCollecting) = (nil, [], 0, nil, false)
    }

    private func open(_ book: Book, at place: Place, model: LibraryModel) {
        close()
        (self.book, self.place, isCollecting) = (book, place, true)
        collecting = Task {
            await collect(book, model: model)
            if !Task.isCancelled { isCollecting = false }
        }
    }

    // MARK: - Pages

    /// During a search, the pages it found; otherwise pages from the whole book.
    private func collect(_ book: Book, model: LibraryModel) async {
        guard let library = model.library, let engine = model.engine else { return }
        if let pdf = book.mainPDF {
            var found: [PageHit] = []
            if model.isQuerying {
                found = (try? await model.pages(of: book.id, limit: LeafPlan.limit, engine: engine)) ?? []
            }
            let pages = Set(found.filter(\.isPDFPage).map(\.page)).sorted()
            for await leaf in LeafMaker.leaves(of: LibraryLocation.url(pdf, in: library), pages: pages.isEmpty ? nil : pages) {
                guard !Task.isCancelled else { return }
                leaves.append(leaf)
            }
            return
        }
        guard let every = try? await engine.everyPage(of: book.id) else { return }
        for (id, index) in LeafPlan.spread(every.count).enumerated() {
            let text = (try? await engine.pageText(rowid: every[index].id)) ?? ""
            guard !Task.isCancelled else { return }
            leaves.append(Leaf(id: id, page: every[index].page, rowid: every[index].id,
                               content: .text(String(text.prefix(Self.characters)))))
        }
    }
}
