import SwiftUI

/// The bookcase as it was photographed (Scripts/art/spaces/shelf.py): a back of upright boards with a line of light hidden
/// under the shelf above, and the thick board that things stand on, seen a little from over it.
enum ShelfCase {
    /// The picture: its width, its height, and where the board begins under the back.
    private static let width = 1600.0, tall = 340.0, back = 300.0
    /// From the far side of the board to where things stand on it.
    private static let depth = 14.0
    /// From where things stand to the foot of the board's front.
    static let foot = tall - back - depth
    /// The board's front alone.
    static let front = 20.0

    /// Draws one shelf over all of `size`. The next one begins right under it.
    /// - Parameter floor: where things stand. The back over it is as tall as they need, its grain is upright.
    @MainActor static func draw(in context: GraphicsContext, size: CGSize, floor: Double, _ scheme: ColorScheme) {
        let edge = (floor - depth).rounded()
        // A point under the board as well, so that no wall shows between the two.
        part(in: context, of: 0...back, over: CGRect(x: 0, y: 0, width: size.width, height: edge + 1), scheme)
        part(in: context, of: back...tall, over: CGRect(x: 0, y: edge, width: size.width, height: size.height - edge), scheme)
    }

    /// The shade of what stands on a shelf: soft on the back behind it, dark where it touches the board.
    static func shade(_ things: [CGRect], in context: GraphicsContext, _ scheme: ColorScheme) {
        guard !things.isEmpty else { return }
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 6))
            let behind = Path { path in things.forEach { path.addRect($0.offsetBy(dx: 5, dy: 2)) } }
            layer.fill(behind, with: .color(.black.opacity(scheme == .dark ? 0.5 : 0.26)))
        }
        for thing in things {
            let touch = CGRect(x: thing.minX, y: thing.maxY - 0.5, width: thing.width, height: 6)
            context.fill(Path(touch), with: .linearGradient(Gradient(colors: [.black.opacity(0.5), .clear]), startPoint: touch.origin,
                                                            endPoint: CGPoint(x: touch.minX, y: touch.maxY)))
        }
    }

    /// The books a search passed over: one shade of them all in the wood, so that those it found stand out.
    static func ghosts(_ books: [CGRect], in context: GraphicsContext, _ scheme: ColorScheme) {
        let row = Path { path in books.forEach { path.addRect($0.insetBy(dx: -1.5, dy: 0)) } }
        context.fill(row, with: .color(.black.opacity(scheme == .dark ? 0.24 : 0.07)))
    }

    /// Stretches a band of the picture over `rect`, side by side, every other time mirrored, so that no seam shows.
    @MainActor private static func part(in context: GraphicsContext, of band: ClosedRange<Double>, over rect: CGRect, _ scheme: ColorScheme) {
        guard rect.height > 0 else { return }
        let picture = context.resolve(Image(nsImage: Stage.photograph(scheme == .dark ? "ShelfNight" : "ShelfDay")).interpolation(.high))
        let stretch = rect.height / (band.upperBound - band.lowerBound)
        var clipped = context
        clipped.clip(to: Path(rect))
        for (n, x) in stride(from: rect.minX, to: rect.maxX, by: width).enumerated() {
            let isStraight = n.isMultiple(of: 2)
            var place = clipped
            place.translateBy(x: isStraight ? x : x + width, y: rect.minY - band.lowerBound * stretch)
            place.scaleBy(x: isStraight ? 1 : -1, y: 1)
            place.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: tall * stretch))
        }
    }
}

/// One shelf, or as many as there is room for, with nothing on them. They run on under a scroll bar that never goes away,
/// to the side of the room, where the scroll view does not cut them.
struct EmptyShelves: View {
    @Environment(\.colorScheme) private var colorScheme
    /// Where things would stand on each, from its top.
    let floor: Double

    var body: some View {
        Canvas { context, size in
            let pitch = floor + ShelfCase.foot
            for y in stride(from: 0, to: size.height, by: pitch) {
                var place = context
                place.translateBy(x: 0, y: y)
                ShelfCase.draw(in: place, size: CGSize(width: size.width, height: pitch), floor: floor, colorScheme)
            }
        }
        .padding(.trailing, -ShelfView.gutter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The front of the board over the first shelf.
struct ShelfTop: View {
    let height: Double

    var body: some View {
        EmptyShelves(floor: ShelfCase.front).frame(height: ShelfCase.front + ShelfCase.foot)
            .frame(height: height, alignment: .bottom)
            .clipShape(Rectangle().size(width: 100_000, height: height))
    }
}
