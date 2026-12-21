import CoreGraphics
import Foundation
import Observation
import SwiftUI

/// The book being leafed through: opened by dragging across it, its pages turn with the pointer.
@MainActor @Observable
final class LeafDesk {
    static let space = "leaves"
    /// A press that moves less than this is a click.
    static let slack = 4.0

    private(set) var book: Book?
    /// Where the book stands, in the coordinate space of the shelves or the list.
    private(set) var place = CGRect.zero
    private(set) var leaves: [Leaf] = []
    private(set) var isCollecting = false
    /// ⌥ is held: a drag carries the book to a topic instead.
    var isFiling = false

    /// How many pages the pointer has turned; between two whole numbers a page is on its way over.
    private var wanted = 0.0
    /// The way that turns pages forward: the way the book was first dragged.
    @ObservationIgnored private var forward = -1.0
    /// The drag going on: where it began, and the pages turned by then.
    @ObservationIgnored private var hold: (point: CGPoint, turned: Double)?
    @ObservationIgnored private var collecting: Task<Void, Never>?

    /// Of a page of text; more does not fit the card.
    private static let characters = 1400

    /// As far as pages are drawn: the rest of the way is made up when they are.
    var turned: Double { min(wanted, Double(max(leaves.count - 1, 0))) }
    var shown: Int { Int(turned.rounded()) }

    /// Across the book, which opens its card, or across the card of the open book.
    func drag(_ drag: DragGesture.Value, over book: Book, at place: CGRect? = nil, model: LibraryModel) {
        if self.book?.id != book.id { open(book, at: place ?? .zero, model: model) }
        let width = drag.translation.width
        if hold?.point != drag.startLocation {
            forward = LeafPlan.forward(width, turned: turned, before: forward)
            hold = (drag.startLocation, turned)
        }
        wanted = LeafPlan.turned(from: hold?.turned ?? 0, by: width * forward)
    }

    /// A page let go halfway falls to the nearer side.
    func letGo() {
        hold = nil
        wanted = wanted.rounded()
    }

    func close() {
        collecting?.cancel()
        (book, leaves, wanted, hold, isCollecting) = (nil, [], 0, nil, false)
    }

    private func open(_ book: Book, at place: CGRect, model: LibraryModel) {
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
