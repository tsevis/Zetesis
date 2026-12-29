import SwiftUI

/// The shop window: a photograph of an empty one for the season, and everything that changes drawn on it.
struct WindowStage<Cover: View, Bell: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let season: Season
    /// The topic's name, over the glass.
    let name: String
    let plan: WindowPlan
    /// What the shop's assistant does; nil while the window is open.
    var step: ShopService.Step?
    /// A book as tall and as wide as it may be.
    @ViewBuilder let cover: (WindowBook, CGSize) -> Cover
    /// The bell on the wall, for the scale and whether it is night.
    @ViewBuilder let bell: (Double, Bool) -> Bell

    var body: some View {
        GeometryReader { room in
            let (scale, origin) = WindowPlace.filling(room.size), picture = WindowPlace.picture
            ZStack(alignment: .topLeading) {
                photograph.frame(width: picture.width * scale, height: picture.height * scale)
                    .offset(x: origin.x + picture.minX * scale, y: origin.y)
                things(scale).offset(x: origin.x, y: origin.y)
                SeasonFall(season: season).allowsHitTesting(false).accessibilityHidden(true)
            }
            .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
            .clipped()
        }
    }

    private var isNight: Bool { colorScheme == .dark }

    private var photograph: Image {
        Image(nsImage: Stage.photograph("Window\(season.rawValue.capitalized)\(isNight ? "Night" : "Day")")).resizable().interpolation(.high)
    }

    private func things(_ scale: Double) -> some View {
        ZStack(alignment: .topLeading) {
            ShopSign(text: name, size: WindowPlace.signSize * scale, isNight: isNight)
                .placed(in: WindowPlace.sign, scale)
                .accessibilityAddTraits(.isHeader)
            // The best stand nearest the middle: one to the left, one to the right, and so on.
            row(plan.shelf.enumerated().filter { $0.offset % 2 == 0 }.map(\.element).reversed(), in: WindowPlace.left, from: .trailing, scale)
            row(plan.shelf.enumerated().filter { $0.offset % 2 == 1 }.map(\.element), in: WindowPlace.right, from: .leading, scale)
            if let hero = plan.hero { standing(hero, in: WindowPlace.hero, front: WindowPlace.heroFront, scale) }
            WindowBlind(step: step, season: season, isNight: isNight, photograph: photograph, scale: scale)
            bell(scale, isNight)
            cart(scale)
        }
        .frame(width: WindowPlace.needed.maxX * scale, height: WindowPlace.picture.height * scale, alignment: .topLeading)
    }

    /// Up to half a shelf of books, side by side from the end that is nearest the middle of the window.
    private func row(_ books: [WindowBook], in place: CGRect, from end: HorizontalAlignment, _ scale: Double) -> some View {
        let cell = place.width / Double(WindowPlan.shelfCount / 2)
        let start = end == .leading ? place.minX : place.maxX - cell * Double(books.count)
        return ForEach(Array(books.enumerated()), id: \.element.id) { n, book in
            standing(book, in: CGRect(x: start + cell * Double(n), y: place.minY, width: cell, height: place.height), front: WindowPlace.ledgeFront, scale)
        }
    }

    /// A book in its place, and its card on the front under it.
    @ViewBuilder
    private func standing(_ book: WindowBook, in place: CGRect, front: Double?, _ scale: Double) -> some View {
        let room = CGSize(width: (place.width - 14) * scale, height: place.height * scale)
        cover(book, room)
            .frame(width: room.width, height: room.height, alignment: .bottom)
            .position(x: place.midX * scale, y: place.midY * scale)
        if let front, book.citedBy > 0 || book.courses > 0 {
            LedgeNote(book: book, size: WindowPlace.noteSize * scale, isNight: isNight)
                .position(x: place.midX * scale, y: front * scale)
        }
    }

    /// The free books, in the cart on the pavement.
    @ViewBuilder
    private func cart(_ scale: Double) -> some View {
        let place = WindowPlace.cart, cell = place.width / Double(WindowPlan.freeCount)
        let start = place.midX - cell * Double(plan.free.count) / 2
        ZStack(alignment: .topLeading) {
            ForEach(Array(plan.free.enumerated()), id: \.element.id) { n, book in
                standing(book, in: CGRect(x: start + cell * Double(n), y: place.minY, width: cell, height: place.height), front: nil, scale)
            }
        }
        .frame(width: WindowPlace.needed.maxX * scale, height: WindowPlace.picture.height * scale, alignment: .topLeading)
        .mask(alignment: .top) { Rectangle().frame(height: WindowPlace.cartEdge * scale) }
        if !plan.free.isEmpty {
            Text("Free").font(ShopType.face(WindowPlace.freeSize * scale)).tracking(WindowPlace.freeSize * scale * 0.04)
                .foregroundStyle(isNight ? Color(hex: 0xFFF0D6).opacity(0.92) : Color(hex: 0x2E1C0E).opacity(0.9))
                .position(x: place.midX * scale, y: WindowPlace.cartFront * scale)
        }
    }
}

private extension View {
    func placed(in frame: CGRect, _ scale: Double) -> some View {
        self.frame(width: frame.width * scale, height: frame.height * scale).position(x: frame.midX * scale, y: frame.midY * scale)
    }
}
