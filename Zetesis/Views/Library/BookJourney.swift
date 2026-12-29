import SwiftUI

/// From the library to the shelves and back: the same books, small in their bookcase, grow to their places on the shelf
/// while the rooms change behind them.
@MainActor @Observable
final class BookJourney {
    struct Traveller: Identifiable {
        let book: Book, traits: CoverTraits, picture: CGImage?
        /// Where it stood, in the window, and whether it showed its cover there.
        let from: CGRect, wasCover: Bool
        var id: Int64 { book.id }
    }

    struct Stand {
        let frame: CGRect, isCover: Bool
    }

    /// Where a room's books stand, counted from a corner that scrolls about in the window.
    struct Places {
        let stands: [Int64: Stand], corner: ShelfPlace

        @MainActor subscript(book: Int64) -> Stand? {
            stands[book].map { stand in
                let (at, scale) = (stand.frame, corner.scale)
                return Stand(frame: CGRect(x: at.minX * scale + corner.frame.minX, y: at.minY * scale + corner.frame.minY,
                                           width: at.width * scale, height: at.height * scale), isCover: stand.isCover)
            }
        }
    }

    private(set) var travellers: [Traveller] = []
    /// The books on their way: neither room draws them.
    private(set) var onTheWay: Set<Int64> = []
    private(set) var start = Date.distantPast
    /// The book that was clicked in the library: the shelves open at it.
    @ObservationIgnored var wanted: Int64?
    /// Where one stood before the wall of the library: there one comes back to.
    @ObservationIgnored var camera: HallCamera?
    /// Kept by the rooms as their books are set out.
    @ObservationIgnored var places: [Room: Places] = [:]
    /// Made for the books that come near enough to be read.
    @ObservationIgnored private var arts: [Int64: BookArt] = [:]
    @ObservationIgnored private var ending: Task<Void, Never>?

    static let duration = 0.5

    /// Whether books go along between these two rooms.
    static func joins(_ one: Room, _ other: Room) -> Bool { Set([one, other]) == [.library, .shelves] }

    /// Sets the books off from where they stand in the room that is left. Only those that the next room has too.
    func setOff(from room: Room, model: LibraryModel, going: (Book) -> Bool) {
        guard let places = places[room] else { return }
        arts = [:]
        travellers = places.stands.keys.compactMap { id in
            guard let stand = places[id], let book = model.booksByID[id], going(book) else { return nil }
            let picture = model.covers.cached(book.key, .full) ?? model.covers.cached(book.key, .tile)
            return Traveller(book: book, traits: model.covers.traits(for: book), picture: picture, from: stand.frame, wasCover: stand.isCover)
        }
        onTheWay = Set(travellers.map(\.id))
        start = .now
        ending?.cancel()
        ending = Task {
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { (travellers, onTheWay) = ([], []) }
        }
    }

    func art(of one: Traveller) -> BookArt {
        if let art = arts[one.id] { return art }
        let art = BookArt(book: one.book, traits: one.traits, picture: one.picture)
        arts[one.id] = art
        return art
    }
}

/// The books on their way, over both rooms.
struct BookJourneyView: View {
    let journey: BookJourney
    let to: Room
    /// A book as narrow as this shows only its colour.
    private static let far = 7.0

    var body: some View {
        if !journey.travellers.isEmpty {
            GeometryReader { geometry in
                let window = geometry.frame(in: .global)
                TimelineView(.animation) { timeline in
                    let time = min(max(timeline.date.timeIntervalSince(journey.start) / BookJourney.duration, 0), 1)
                    Canvas { context, _ in
                        context.translateBy(x: -window.minX, y: -window.minY)
                        // Asked anew for every picture: the shelves settle while the books are on their way.
                        let places = journey.places[to]
                        for one in journey.travellers { draw(one, to: places?[one.id], at: time, seen: window, in: context) }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func draw(_ one: BookJourney.Traveller, to stand: BookJourney.Stand?, at time: Double, seen: CGRect, in context: GraphicsContext) {
        let gone = time * time * time * (time * (6 * time - 15) + 10)
        // A book whose place is out of sight fades where it stands.
        let from = one.from, to = stand?.frame ?? from
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * gone }
        let rect = CGRect(x: between(from.minX, to.minX), y: between(from.minY, to.minY),
                          width: between(from.width, to.width), height: between(from.height, to.height))
        guard rect.intersects(seen) else { return }
        var context = context
        if stand == nil { context.opacity = max(1 - 2 * time, 0) }
        guard rect.width > Self.far else { return BookArt.drawFarSpine(one.traits.spine, context, in: rect) }
        let art = journey.art(of: one)
        let cover = (one.wasCover ? 1 - gone : 0) + (stand?.isCover == true ? gone : 0)
        if cover < 1 {
            // As large as it will be, and brought to size as a picture: its letters are written once and not for every step.
            let whole = from.width > to.width ? from.size : to.size
            var spine = context
            spine.translateBy(x: rect.minX, y: rect.minY)
            spine.scaleBy(x: rect.width / whole.width, y: rect.height / whole.height)
            art.drawSpine(spine, in: CGRect(origin: .zero, size: whole))
        }
        if cover > 0 {
            context.opacity *= cover
            art.drawTile(context, in: rect)
        }
    }
}
