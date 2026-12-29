import SwiftUI

/// The metal of the rack of duplicates, and the orange of Zetesis, for light and dark windows.
struct CartLook {
    /// The metal in the light, as it is, and in the shade.
    let shine, steel, shade: Color
    let rubber, rim: Color

    init(_ scheme: ColorScheme) { self = scheme == .dark ? Self.dark : Self.light }

    private init(shine: RGB, steel: RGB, shade: RGB, rubber: RGB, rim: RGB) {
        (self.shine, self.steel, self.shade) = (shine.color, steel.color, shade.color)
        (self.rubber, self.rim) = (rubber.color, rim.color)
    }

    private static let light = CartLook(shine: RGB(r: 0.95, g: 0.82, b: 0.56), steel: RGB(r: 0.68, g: 0.47, b: 0.20),
                                        shade: RGB(r: 0.36, g: 0.22, b: 0.08), rubber: RGB(r: 0.17, g: 0.16, b: 0.15),
                                        rim: RGB(r: 0.90, g: 0.36, b: 0.17))
    private static let dark = CartLook(shine: RGB(r: 0.72, g: 0.56, b: 0.34), steel: RGB(r: 0.50, g: 0.32, b: 0.13),
                                       shade: RGB(r: 0.25, g: 0.14, b: 0.06), rubber: RGB(r: 0.30, g: 0.27, b: 0.25),
                                       rim: RGB(r: 0.88, g: 0.38, b: 0.20))

    /// A metal tube, lit along its length.
    var tube: Gradient { Gradient(stops: [.init(color: shade, location: 0), .init(color: shine, location: 0.3),
                                          .init(color: steel, location: 0.62), .init(color: shade, location: 1)]) }
}

/// A librarian's cart: a walnut platform in a brass tray, on wheels with orange spokes, open at the left and
/// closed at the right by the panel its handle stands on (CartHandle). It draws out like a telescope,
/// as long as its books need, and every section that comes out lets down wheels of its own.
struct CartFrame: View, Animatable {
    @Environment(\.colorScheme) private var colorScheme
    /// From the open end to the end the handle is on.
    var length: Double
    let bookHeight: Double
    /// How far the cart has rolled from its place; its wheels turn with it.
    var rolled = 0.0

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(length, rolled) }
        set { (length, rolled) = (newValue.first, newValue.second) }
    }

    /// Above the books: a raised book and the buttons over it.
    static let headroom = 30.0
    /// The front of the platform and the wheels.
    static let under = 56.0
    /// From the view's sides to the cart's ends; the handle reaches out past the right one.
    nonisolated static let left = 14.0, right = 84.0
    /// A cart is not folded shorter than this.
    static let shortest = 132.0
    /// The length of the sections a cart draws out in.
    static let section = 190.0
    /// The panel at the closed end stands this far from the last book.
    private static let panel = 8.0
    private static let wheelInset = 24.0, axles = (front: -12.0, back: 42.0), ground = 42.0
    /// A section's wheels come down over this length, once the section has this much room.
    private static let wheelRoom = 30.0, wheelGrowth = 26.0
    /// Sections that one picture of the platform is used for, before the next one begins at a joint.
    private static let run = 8

    static func height(_ bookHeight: Double) -> Double { headroom + bookHeight + under }

    /// Where the handle's picture lies on a cart this long.
    static func handlePlace(length: Double, bookHeight: Double) -> CGPoint {
        CartPicture.handle.place(at: CGPoint(x: left + length + panel, y: headroom + bookHeight)).origin
    }

    /// Where the sections of a cart this long meet, from its open end.
    static func joints(_ length: Double) -> [Double] {
        Array(stride(from: section, to: length - wheelInset - wheelRoom, by: section))
    }

    var body: some View {
        Canvas { context, _ in draw(context) }
            .colorMultiply(colorScheme == .dark ? CartPicture.dusk : .white)
            .frame(height: Self.height(bookHeight))
            .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext) {
        let floor = Self.headroom + bookHeight, start = Self.left, end = start + length + Self.panel
        let joints = Self.joints(length).map { start + $0 }, last = end - Self.wheelInset
        let wheels = [(x: start + Self.wheelInset, down: 1.0)]
            + joints.map { (x: $0, down: min((last - $0 - Self.wheelRoom) / Self.wheelGrowth, 1)) } + [(x: last, down: 1.0)]

        drawShadow(context, from: start, to: end, floor: floor)
        // The far wheels first: the near ones stand before them, and the platform before all.
        for depth in [Self.axles.back, Self.axles.front] {
            for wheel in wheels { drawWheel(context, at: wheel.x, down: wheel.down, depth: depth, floor: floor) }
        }
        drawPlatform(context, from: start, to: end - CartPicture.join, floor: floor)
        for joint in joints where joint < end - CartPicture.join { CartPicture.band.draw(in: context, at: CGPoint(x: joint, y: floor)) }
        CartPicture.end.draw(in: context, at: CGPoint(x: end, y: floor))
    }

    /// The platform as far as its closed end: one picture, cut across, and for a very long cart more of them, each
    /// from a joint on, where the clamp covers the cut.
    private func drawPlatform(_ context: GraphicsContext, from start: Double, to end: Double, floor: Double) {
        var from = start, zero = start
        while from < end {
            let to = min(zero + Double(Self.run) * Self.section, end)
            var cut = context
            cut.clip(to: Self.across(from: from == start ? start - Self.left : from, to: to, floor: floor))
            CartPicture.deck.draw(in: cut, at: CGPoint(x: zero, y: floor))
            // The next picture's own first section, with its open end, stays hidden under this one.
            (from, zero) = (to, to - Self.section)
        }
    }

    /// What lies between two cuts straight across the platform, which are seen aslant.
    private static func across(from: Double, to: Double, floor: Double) -> Path {
        func edge(_ x: Double) -> [CGPoint] {
            let near = CGPoint(x: x + CartPicture.front * CartPicture.depth.right, y: floor - CartPicture.front * CartPicture.depth.up)
            let far = CGPoint(x: x + CartPicture.back * CartPicture.depth.right, y: floor - CartPicture.back * CartPicture.depth.up)
            return [CGPoint(x: near.x, y: floor + under), near, far, CGPoint(x: far.x, y: 0)]
        }
        return Path { $0.addLines(edge(from) + edge(to).reversed()); $0.closeSubpath() }
    }

    /// The shadow the cart throws on the floor.
    private func drawShadow(_ context: GraphicsContext, from start: Double, to end: Double, floor: Double) {
        var soft = context
        soft.addFilter(.blur(radius: 5))
        func spot(_ x: Double, _ depth: Double) -> CGPoint {
            CGPoint(x: x + depth * CartPicture.depth.right, y: floor + Self.ground - depth * CartPicture.depth.up)
        }
        let (front, back) = (CartPicture.front, CartPicture.back)
        soft.fill(Path { $0.addLines([spot(start, front), spot(end, front), spot(end, back), spot(start, back)]) },
                  with: .color(.black.opacity(0.38)))
    }

    /// Wheels that are still coming down from the platform are smaller and fainter.
    private func drawWheel(_ context: GraphicsContext, at x: Double, down: Double, depth: Double, floor: Double) {
        guard down > 0 else { return }
        var context = context
        context.translateBy(x: x + depth * CartPicture.depth.right, y: floor - depth * CartPicture.depth.up)
        context.opacity = min(down * 2, 1)
        context.scaleBy(x: 0.5 + 0.5 * down, y: 0.5 + 0.5 * down)
        CartPicture.wheel.draw(CartWheel.turn(at: x + rolled), in: context, at: .zero)
    }
}

/// A small cart, for a title or a row in a list.
struct CartGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func x(_ share: Double) -> Double { rect.minX + share * w }
        func y(_ share: Double) -> Double { rect.minY + share * h }
        var path = Path()
        // Three books, the last one leaning.
        path.addRoundedRect(in: CGRect(x: x(0.30), y: y(0.14), width: 0.14 * w, height: 0.50 * h), cornerSize: CGSize(width: 1, height: 1))
        path.addRoundedRect(in: CGRect(x: x(0.48), y: y(0.24), width: 0.14 * w, height: 0.40 * h), cornerSize: CGSize(width: 1, height: 1))
        var leaning = Path()
        leaning.addRoundedRect(in: CGRect(x: x(0.67), y: y(0.19), width: 0.13 * w, height: 0.45 * h), cornerSize: CGSize(width: 1, height: 1))
        path.addPath(leaning.applying(CGAffineTransform(translationX: x(0.74), y: y(0.64)).rotated(by: 0.22)
            .translatedBy(x: -x(0.74), y: -y(0.64))))
        // The board, the handle and the wheels.
        path.addRoundedRect(in: CGRect(x: x(0.20), y: y(0.66), width: 0.76 * w, height: 0.09 * h), cornerSize: CGSize(width: 1, height: 1))
        path.addRoundedRect(in: CGRect(x: x(0.16), y: y(0.20), width: 0.08 * w, height: 0.55 * h), cornerSize: CGSize(width: 1, height: 1))
        path.addRoundedRect(in: CGRect(x: x(0.02), y: y(0.16), width: 0.20 * w, height: 0.09 * h), cornerSize: CGSize(width: 1, height: 1))
        path.addEllipse(in: CGRect(x: x(0.28), y: y(0.80), width: 0.17 * w, height: 0.17 * w))
        path.addEllipse(in: CGRect(x: x(0.72), y: y(0.80), width: 0.17 * w, height: 0.17 * w))
        return path
    }
}

/// How many books wait on a cart, beside a topic's name.
struct CartMark: View {
    let count: Int

    var body: some View {
        HStack(spacing: 3) {
            CartGlyph().frame(width: 13, height: 12)
            Text(count, format: .number).font(.caption2.weight(.semibold)).monospacedDigit()
        }
        .foregroundStyle(Color.accentColor)
        .help("\(count) books wait on the cart")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) books wait on the cart")
    }
}
