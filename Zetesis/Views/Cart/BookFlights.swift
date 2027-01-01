import SwiftUI

/// Books on their way from a cart to their places on the shelves. The cart says where its books stand
/// and sends them off; the shelves keep each book's place empty until it lands, and draw it in the air.
@MainActor @Observable
final class BookFlights {
    struct Flight: Identifiable {
        let id: Int64
        let book: Book
        let traits: CoverTraits
        let picture: CGImage?
        /// Where it stood on the cart, in the window.
        let from: CGRect
        /// Seconds after the cart was emptied that it leaves.
        let delay: Double
    }

    private(set) var flights: [Flight] = []
    /// The books in the air, which the shelves do not draw.
    private(set) var inAir: Set<Int64> = []
    /// When the books in the air left the cart, and how many carts were emptied.
    private(set) var start = Date.distantPast
    private(set) var launches = 0
    /// Where the covers on the cart are, in the window. Written whenever the cart moves, and read when
    /// it is emptied: nothing is drawn again for it.
    @ObservationIgnored var standing: [Int64: CGRect] = [:]

    /// The height a book leaves with from a place lower than a book, such as a button.
    private static let lowest = 90.0
    /// Seconds a book is in the air.
    static let duration = 0.5
    /// Seconds from the first book's leaving to the last one's, at most, and between two books, at most.
    private static let spread = 0.32, gap = 0.045

    /// Sends the cart's books off, from left to right. Books scrolled out of the cart's ends, which
    /// are `within`, leave from the end they are behind.
    func launch(_ books: [Book], within cart: CGRect, covers: CoverDesk) {
        let leaving = books.filter { standing[$0.id] != nil }
        guard !leaving.isEmpty else { return }
        let gap = min(Self.gap, Self.spread / Double(leaving.count))
        flights = leaving.enumerated().map { place, book in
            let stood = standing[book.id] ?? .zero
            let x = min(max(stood.minX, cart.minX), max(cart.maxX - stood.width, cart.minX))
            return Flight(id: book.id, book: book, traits: covers.traits(for: book), picture: covers.cached(book.key, .full),
                          from: stood.offsetBy(dx: x - stood.minX, dy: 0), delay: gap * Double(place))
        }
        (inAir, start, launches) = (Set(leaving.map(\.id)), .now, launches + 1)
    }

    /// Sends off books that stand on no cart, from the middle of a place in the window. Each leaves in its own shape,
    /// whatever the place's is.
    func launch(_ books: [Book], from place: CGRect, covers: CoverDesk) {
        let stood = standing
        for book in books {
            let size = CartBookFace.size(of: covers.traits(for: book), height: max(place.height, Self.lowest))
            standing[book.id] = CGRect(x: place.midX - size.width / 2, y: place.midY - size.height / 2, width: size.width, height: size.height)
        }
        launch(books, within: .infinite, covers: covers)
        // What is on the cart as well stands there still.
        standing = stood
    }

    /// Gives each book its place on the shelf as it comes down. Shelves that leave the window meanwhile
    /// have every book stand at once.
    func landInTurn() async {
        let launch = launches
        for flight in flights.sorted(by: { $0.delay < $1.delay }) {
            let wait = flight.delay + Self.duration - Date.now.timeIntervalSince(start)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if Task.isCancelled { break }
            inAir.remove(flight.id)
        }
        // A cart emptied meanwhile has its own books in the air by now.
        if launch == launches { (flights, inAir) = ([], []) }
    }
}

/// The books in the air, drawn over the shelves and the cart.
struct BookFlightsView: View {
    let flights: BookFlights
    let rows: [ShelfRow]
    let zoom: ShelfZoom
    /// Where the shelves are in the window, as they scroll.
    let wall: ShelfPlace

    /// How far above the higher of its two ends a book's way is drawn, as a share of the way's length
    /// and within these limits.
    private static let arch = 0.22, lowestArch = 36.0, highestArch = 130.0
    /// Degrees a book leans at the top of its way.
    private static let lean = 7.0
    /// How far up a book goes that has no place on the shelves in view, before it is gone.
    private static let lost = 220.0

    var body: some View {
        if !flights.flights.isEmpty {
            let places = places
            GeometryReader { geometry in
                let origin = geometry.frame(in: .global).origin
                TimelineView(.animation) { timeline in
                    let seconds = timeline.date.timeIntervalSince(flights.start)
                    Canvas { context, _ in
                        var context = context
                        context.translateBy(x: -origin.x, y: -origin.y)
                        for flight in flights.flights where flights.inAir.contains(flight.id) {
                            draw(flight, at: seconds, to: places[flight.id].map { Self.standing(row: $0.row, $0.slot, zoom: zoom, wall: wall.frame) }, in: context)
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: flights.launches) { await flights.landInTurn() }
        }
    }

    /// The shelf and the slot of every book in the air that has one.
    private var places: [Int64: (row: Int, slot: ShelfRow.Slot)] {
        let wanted = flights.inAir
        var places: [Int64: (row: Int, slot: ShelfRow.Slot)] = [:]
        for (index, row) in rows.enumerated() {
            for slot in row.slots where wanted.contains(slot.item.id) { places[slot.item.id] = (index, slot) }
        }
        return places
    }

    /// Where a book stands in the window, as its shelf draws it (ShelfRowView).
    static func standing(row: Int, _ slot: ShelfRow.Slot, zoom: ShelfZoom, wall: CGRect) -> CGRect {
        let floor = ShelfRowView.headroom(zoom.level) + zoom.rowHeight
        let shelf = wall.minY + ShelfView.padding + Double(row) * (floor + ShelfRowView.footroom(zoom.level))
        return CGRect(x: wall.minX + ShelfView.margin + slot.x, y: shelf + floor - slot.item.height,
                      width: slot.item.width, height: slot.item.height)
    }

    /// A book goes over an arch, higher than both its ends, and comes down onto the shelf; it grows or
    /// shrinks on the way to the size it has there.
    private func draw(_ flight: BookFlights.Flight, at seconds: Double, to place: CGRect?, in context: GraphicsContext) {
        let time = min(max((seconds - flight.delay) / BookFlights.duration, 0), 1)
        let gone = time * time * (3 - 2 * time), left = 1 - gone
        let from = flight.from, to = place ?? from.offsetBy(dx: 0, dy: -Self.lost)
        let way = hypot(to.midX - from.midX, to.midY - from.midY)
        let top = min(from.midY, to.midY) - min(max(way * Self.arch, Self.lowestArch), Self.highestArch)
        let centre = CGPoint(x: left * left * from.midX + 2 * left * gone * (from.midX + to.midX) / 2 + gone * gone * to.midX,
                             y: left * left * from.midY + 2 * left * gone * top + gone * gone * to.midY)
        let size = CGSize(width: from.width + (to.width - from.width) * gone, height: from.height + (to.height - from.height) * gone)

        var context = context
        context.translateBy(x: centre.x, y: centre.y)
        context.rotate(by: .degrees(sin(.pi * gone) * Self.lean * (to.midX < from.midX ? -1 : 1)))
        if place == nil { context.opacity = left }
        BookArt(book: flight.book, traits: flight.traits, picture: flight.picture)
            .drawCover(context, in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
    }
}
