import SwiftUI

/// The measures and colours of the rack of duplicates: makeshift steel shelving in a back room, where
/// the copies of a book wait between two bookends until one of them is kept.
enum Rack {
    static let bookHeight = 118.0
    /// Room above the books for the ribbon on the copy to keep.
    static let headroom = 26.0
    /// The deck's front, which carries the card of each group.
    static let beam = 24.0
    /// Under the deck, before the next one.
    static let under = 22.0
    /// From the window's side to the first group: the upright and some air.
    static let side = 40.0
    static let upright = 16.0
    /// Between two groups.
    static let gap = 30.0
    static let bookend = 12.0

    static var deckHeight: Double { headroom + bookHeight + CartBookFace.margin + beam + under }

    /// How wide a group stands: its covers between its two bookends.
    static func width(of books: [Book], traits: (Book) -> CoverTraits) -> Double {
        books.reduce(2 * bookend) { $0 + CartBookFace.size(of: traits($1), height: bookHeight).width + 2 * CartBookFace.margin }
    }
}

struct RackLook {
    let wall: [Color]
    let steel: CartLook
    let card, ink: Color

    init(_ scheme: ColorScheme) {
        steel = CartLook(scheme)
        if scheme == .dark {
            wall = [RGB(r: 0.125, g: 0.13, b: 0.14).color, RGB(r: 0.075, g: 0.08, b: 0.088).color]
            (card, ink) = (RGB(r: 0.87, g: 0.86, b: 0.82).color, RGB(r: 0.12, g: 0.12, b: 0.13).color)
        } else {
            wall = [RGB(r: 0.905, g: 0.91, b: 0.918).color, RGB(r: 0.835, g: 0.842, b: 0.855).color]
            (card, ink) = (RGB(r: 0.99, g: 0.985, b: 0.96).color, RGB(r: 0.16, g: 0.16, b: 0.18).color)
        }
    }
}

/// One deck of the rack, drawn behind its groups: two punched uprights and the steel shelf between them.
struct RackDeckFrame: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let look = RackLook(colorScheme)
        Canvas { context, size in
            let floor = size.height - Rack.under - Rack.beam
            for x in [Rack.side - Rack.upright - 8, size.width - Rack.side + 8] { upright(context, look, x: x, height: size.height) }
            let deck = CGRect(x: Rack.side - 14, y: floor, width: size.width - 2 * Rack.side + 28, height: Rack.beam)
            context.fill(Path(CGRect(x: deck.minX + 6, y: deck.maxY, width: deck.width - 12, height: 12)), with: .linearGradient(
                Gradient(colors: [.black.opacity(0.22), .clear]), startPoint: CGPoint(x: 0, y: deck.maxY),
                endPoint: CGPoint(x: 0, y: deck.maxY + 12)))
            context.fill(Path(roundedRect: deck, cornerRadius: 2), with: .linearGradient(
                look.steel.plate, startPoint: deck.origin, endPoint: CGPoint(x: deck.minX, y: deck.maxY)))
            context.fill(Path(CGRect(x: deck.minX, y: deck.minY, width: deck.width, height: 1.5)), with: .color(look.steel.shine))
            for x in [deck.minX + 7, deck.maxX - 7] { bolt(context, look, at: CGPoint(x: x, y: deck.midY)) }
        }
    }

    /// A slotted angle post: steel, with a hole every so often for a bolt.
    private func upright(_ context: GraphicsContext, _ look: RackLook, x: Double, height: Double) {
        let post = CGRect(x: x, y: 0, width: Rack.upright, height: height)
        context.fill(Path(post), with: .linearGradient(look.steel.tube, startPoint: post.origin,
                                                       endPoint: CGPoint(x: post.maxX, y: post.minY)))
        var y = 9.0
        while y < height - 4 {
            context.fill(Path(roundedRect: CGRect(x: post.midX - 2.5, y: y, width: 5, height: 9), cornerRadius: 2.5),
                         with: .color(look.steel.rubber.opacity(0.55)))
            y += 22
        }
    }

    private func bolt(_ context: GraphicsContext, _ look: RackLook, at centre: CGPoint) {
        let head = CGRect(x: centre.x - 4, y: centre.y - 4, width: 8, height: 8)
        context.fill(Path(ellipseIn: head), with: .color(look.steel.shade))
        context.fill(Path(ellipseIn: head.insetBy(dx: 1.5, dy: 1.5)), with: .color(look.steel.shine))
    }
}

/// A steel bookend, seen from the front: an upright plate on a foot that goes under the books.
struct Bookend: View {
    @Environment(\.colorScheme) private var colorScheme
    let isLeading: Bool

    var body: some View {
        let look = RackLook(colorScheme)
        Canvas { context, size in
            let plate = CGRect(x: isLeading ? size.width - 5 : 0, y: size.height * 0.2, width: 5, height: size.height * 0.8)
            context.fill(Path(roundedRect: plate, cornerRadius: 2), with: .color(look.steel.rubber))
            context.fill(Path(CGRect(x: plate.minX + 1, y: plate.minY + 2, width: 1, height: plate.height - 4)),
                         with: .color(look.steel.shine.opacity(0.35)))
            let foot = CGRect(x: 0, y: size.height - 3, width: size.width, height: 3)
            context.fill(Path(roundedRect: foot, cornerRadius: 1), with: .color(look.steel.rubber))
        }
        .frame(width: Rack.bookend, height: Rack.bookHeight * 0.8)
    }
}

/// The card on the deck's front under a group: what the copies are to one another, and how many.
struct RackCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String
    let count: Int

    var body: some View {
        let look = RackLook(colorScheme)
        HStack(spacing: 5) {
            Text(text).lineLimit(1)
            Text(verbatim: "×\(count)").fontWeight(.bold)
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(look.ink)
        .padding(.horizontal, 7)
        .frame(height: 16)
        .background(RoundedRectangle(cornerRadius: 2).fill(look.card))
        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(look.steel.shade.opacity(0.7), lineWidth: 0.75))
    }
}

/// The ribbon that stands out of the copy to keep.
struct KeepRibbon: View {
    static let colour = Color(.sRGB, red: 0.13, green: 0.62, blue: 0.36)

    var body: some View {
        RibbonShape()
            .fill(Self.colour)
            .overlay(alignment: .top) {
                Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white).padding(.top, 5)
            }
            .frame(width: 18, height: 34)
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
            .accessibilityLabel("Suggested to keep")
    }
}

private struct RibbonShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 7))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
