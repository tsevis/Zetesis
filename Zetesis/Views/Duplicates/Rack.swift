import SwiftUI

/// The measures and colours of the shelves of duplicates, where the copies of a book wait between two bookends
/// until one of them is kept.
enum Rack {
    static let bookHeight = 118.0
    /// Room above the books for the ribbon on the copy to keep.
    static let headroom = 34.0
    /// From the window's side to the first group.
    static let side = 30.0
    /// Between two groups.
    static let gap = 30.0
    static let bookend = 12.0

    /// From the top of a shelf to where its books stand. The board's front under them carries the card of each group.
    static var floor: Double { headroom + bookHeight + CartBookFace.margin }
    static var deckHeight: Double { floor + ShelfCase.foot }

    /// How wide a group stands: its covers between its two bookends.
    static func width(of books: [Book], traits: (Book) -> CoverTraits) -> Double {
        books.reduce(2 * bookend) { $0 + CartBookFace.size(of: traits($1), height: bookHeight).width + 2 * CartBookFace.margin }
    }
}

struct RackLook {
    let steel: CartLook
    let card, ink: Color

    init(_ scheme: ColorScheme) {
        steel = CartLook(scheme)
        if scheme == .dark {
            (card, ink) = (RGB(r: 0.87, g: 0.86, b: 0.82).color, RGB(r: 0.12, g: 0.12, b: 0.13).color)
        } else {
            (card, ink) = (RGB(r: 0.99, g: 0.985, b: 0.96).color, RGB(r: 0.16, g: 0.16, b: 0.18).color)
        }
    }
}

/// A black bookend, seen from the front: an upright plate on a foot that goes under the books.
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
