import CoreGraphics
import Foundation
import Observation

/// The book being leafed through under the pointer: waits until the pointer rests on one, collects its
/// pages, and puts it away when the pointer leaves both the book and its card.
@MainActor @Observable
final class LeafDesk {
    static let switchKey = "leafsThrough"
    static let space = "leaves"

    private(set) var book: Book?
    /// Where the book stands, in the coordinate space of the shelves or the list.
    private(set) var place = CGRect.zero
    /// Empty until the first page is drawn; the card appears then.
    private(set) var leaves: [Leaf] = []
    /// The page on top.
    var shown = 0

    /// Shorter, and crossing the shelves would open a book at every step.
    private static let rest = Duration.milliseconds(550)
    /// Time to cross from the book to its card.
    private static let grace = Duration.milliseconds(250)
    /// Of a page of text; more does not fit the card.
    private static let characters = 900

    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var closing: Task<Void, Never>?
    /// The book the pointer is on, opened or not yet.
    @ObservationIgnored private var pointed: Int64?
    @ObservationIgnored private var isOnCard = false

    private static var isOn: Bool { UserDefaults.standard.object(forKey: switchKey) as? Bool ?? true }

    func enter(_ book: Book, at place: CGRect, model: LibraryModel) {
        guard !isOnCard, Self.isOn, pointed != book.id else { return }
        pointed = book.id
        if self.book?.id == book.id { return keep() }
        opening?.cancel()
        opening = Task {
            try? await Task.sleep(for: Self.rest)
            guard !Task.isCancelled else { return }
            keep()
            (self.book, self.place, leaves, shown) = (book, place, [], 0)
            await collect(book, model: model)
        }
    }

    /// The row being left is told after the one being entered: it may put away only its own book.
    func leave(_ id: Int64) {
        guard pointed == id else { return }
        pointed = nil
        if book?.id != id { opening?.cancel() }
        closeSoon()
    }

    func enterCard() {
        isOnCard = true
        // A neighbour crossed on the way here does not open.
        if let pointed, pointed != book?.id { opening?.cancel() }
        keep()
    }

    func leaveCard() {
        (isOnCard, pointed) = (false, nil)
        closeSoon()
    }

    func close() {
        opening?.cancel()
        closing?.cancel()
        (book, leaves, shown, isOnCard) = (nil, [], 0, false)
    }

    private func keep() { closing?.cancel() }

    private func closeSoon() {
        closing?.cancel()
        closing = Task {
            try? await Task.sleep(for: Self.grace)
            guard !Task.isCancelled else { return }
            // Another book may be about to open: only this one is put away.
            if pointed == nil { close() } else { (book, leaves, shown) = (nil, [], 0) }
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
