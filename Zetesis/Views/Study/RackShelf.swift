import SwiftUI

/// One shelf of the wall of papers, as it was photographed: the board the papers lean on, the walnut ledge with its lip,
/// and the rail under it for their names.
enum RackShelf {
    static let height = 336.0
    /// The picture's width; a wider wall has it side by side, every other time mirrored, so that no seam shows.
    private static let width = 1600.0
    /// From the top of the picture to the lip, to the foot of the ledge, and how much of a paper the lip hides.
    static let lip = 246.0, rail = 273.0, hidden = 5.0

    /// Draws the shelves that `size` has room for. The first begins at `top`, which is under zero for a part of one.
    @MainActor static func draw(in context: GraphicsContext, size: CGSize, from top: Double, _ scheme: ColorScheme) {
        let picture = context.resolve(Image(nsImage: Stage.photograph(scheme == .dark ? "RackNight" : "RackDay")).interpolation(.high))
        for y in stride(from: top, to: size.height, by: height) {
            for (n, x) in stride(from: 0, to: size.width, by: width).enumerated() {
                let isStraight = n.isMultiple(of: 2)
                var place = context
                place.translateBy(x: isStraight ? x : x + width, y: y)
                place.scaleBy(x: isStraight ? 1 : -1, y: 1)
                place.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
    }

    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(.sRGB, red: 0.95, green: 0.90, blue: 0.82) : Color(.sRGB, red: 0.20, green: 0.15, blue: 0.11)
    }
}

/// Shelves without anything on them; `from` is where the first begins, over the top when only its foot shows.
struct RackBoards: View {
    @Environment(\.colorScheme) private var colorScheme
    var from = 0.0

    var body: some View {
        Canvas { context, size in RackShelf.draw(in: context, size: size, from: from, colorScheme) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The lip of a shelf, in front of the papers that stand on it.
struct RackLip: View {
    var body: some View { RackBoards(from: -RackShelf.lip).frame(height: RackShelf.rail - RackShelf.lip) }
}
