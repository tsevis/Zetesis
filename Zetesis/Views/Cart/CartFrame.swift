import SwiftUI

/// The colours of a cart, for light and dark windows: a platform trolley of bright steel, with black
/// rubber on its corners and its wheels.
struct CartLook {
    /// Steel in the light, as it is, and in the shade.
    let shine, steel, shade: Color
    let rubber, rim: Color

    init(_ scheme: ColorScheme) { self = scheme == .dark ? Self.dark : Self.light }

    private init(shine: RGB, steel: RGB, shade: RGB, rubber: RGB, rim: RGB) {
        (self.shine, self.steel, self.shade) = (shine.color, steel.color, shade.color)
        (self.rubber, self.rim) = (rubber.color, rim.color)
    }

    private static let light = CartLook(shine: RGB(r: 0.97, g: 0.975, b: 0.98), steel: RGB(r: 0.78, g: 0.80, b: 0.82),
                                        shade: RGB(r: 0.50, g: 0.52, b: 0.55), rubber: RGB(r: 0.13, g: 0.13, b: 0.14),
                                        rim: RGB(r: 0.96, g: 0.74, b: 0.12))
    private static let dark = CartLook(shine: RGB(r: 0.86, g: 0.87, b: 0.89), steel: RGB(r: 0.60, g: 0.62, b: 0.65),
                                       shade: RGB(r: 0.34, g: 0.36, b: 0.39), rubber: RGB(r: 0.21, g: 0.21, b: 0.22),
                                       rim: RGB(r: 0.88, g: 0.66, b: 0.10))

    /// Steel seen from the side, lit from above.
    var plate: Gradient { Gradient(colors: [shine, steel, steel, shade]) }
    /// A steel tube, lit along its length.
    var tube: Gradient { Gradient(stops: [.init(color: shade, location: 0), .init(color: shine, location: 0.3),
                                          .init(color: steel, location: 0.62), .init(color: shade, location: 1)]) }
}

/// A librarian's cart seen from the side: a steel platform on rubber wheels, open at the left and
/// closed at the right by the post its handle stands on (CartHandle). It draws out like a telescope,
/// as long as its books need, and every section that comes out lets down a wheel of its own.
struct CartFrame: View, Animatable {
    @Environment(\.colorScheme) private var colorScheme
    /// From the open end to the end the handle is on.
    var length: Double
    let bookHeight: Double

    nonisolated var animatableData: Double {
        get { length }
        set { length = newValue }
    }

    /// Above the books: a raised book and the buttons over it.
    static let headroom = 30.0
    /// The platform and the wheels.
    static let under = 37.0
    /// From the view's sides to the cart's ends; the handle reaches out past the right one.
    nonisolated static let left = 14.0, right = 56.0
    /// A cart is not folded shorter than this.
    static let shortest = 132.0
    /// The length of the sections a cart draws out in.
    static let section = 190.0
    /// The share of a book's height the closed end stands above the platform.
    private static let endShare = 0.58
    private static let deck = 12.0, post = 7.5, bumper = 9.0, wheel = 9.5, wheelInset = 24.0
    /// A section's wheel comes down over this length, once the section has this much room.
    private static let wheelRoom = 30.0, wheelGrowth = 26.0

    static func height(_ bookHeight: Double) -> Double { headroom + bookHeight + under }

    /// Where the handle stands on the closed end of a cart this long.
    static func handleFoot(length: Double, bookHeight: Double) -> CGPoint {
        CGPoint(x: left + length + post / 2, y: headroom + bookHeight * (1 - endShare) + 3)
    }

    /// Where the sections of a cart this long meet, from its open end.
    static func joints(_ length: Double) -> [Double] {
        Array(stride(from: section, to: length - wheelInset - wheelRoom, by: section))
    }

    var body: some View {
        let look = CartLook(colorScheme)
        Canvas { context, size in draw(context, size, look) }
            .frame(height: Self.height(bookHeight))
            .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize, _ look: CartLook) {
        let floor = Self.headroom + bookHeight, start = Self.left, end = Self.left + length
        let ground = size.height - 3, joints = Self.joints(length).map { start + $0 }

        // The shadow the cart throws on the floor.
        var soft = context
        soft.addFilter(.blur(radius: 4))
        soft.fill(Path(ellipseIn: CGRect(x: start - 4, y: size.height - 8, width: length + 14, height: 8)),
                  with: .color(.black.opacity(0.30)))

        // A wheel at each end and under each joint.
        let last = end - Self.wheelInset
        let wheels = [(start + Self.wheelInset, 1.0)] + joints.map { ($0, min((last - $0 - Self.wheelRoom) / Self.wheelGrowth, 1)) }
            + [(last, 1.0)]
        for (x, down) in wheels { drawWheel(context, at: x, down: down, under: floor + Self.deck, ground: ground, look) }

        // The post at the closed end, held to the platform by a bracket.
        let top = floor - bookHeight * Self.endShare
        let post = CGRect(x: end, y: top, width: Self.post, height: floor - top + 2)
        context.fill(Path(roundedRect: post, cornerRadius: Self.post / 2), with: .linearGradient(
            look.tube, startPoint: CGPoint(x: post.minX, y: 0), endPoint: CGPoint(x: post.maxX, y: 0)))
        var bracket = Path()
        bracket.move(to: CGPoint(x: end - 7, y: floor))
        bracket.addLine(to: CGPoint(x: end - 2, y: floor - 15))
        bracket.addLine(to: CGPoint(x: post.maxX + 2, y: floor - 15))
        bracket.addLine(to: CGPoint(x: post.maxX + 4, y: floor))
        bracket.closeSubpath()
        context.fill(bracket, with: .color(look.steel))
        context.stroke(bracket, with: .color(look.shade), lineWidth: 0.8)
        context.fill(Path(ellipseIn: CGRect(x: post.midX - 2, y: floor - 10, width: 4, height: 4)), with: .color(look.shade))

        // The platform; every other section is the thinner one that slides into its neighbour, and a
        // clamp holds each joint.
        let deck = CGRect(x: start - 3, y: floor, width: post.maxX + 3 - start + 3, height: Self.deck)
        func plate(_ rect: CGRect) {
            context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .linearGradient(
                look.plate, startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
        }
        plate(deck)
        for (index, joint) in joints.enumerated() where index.isMultiple(of: 2) {
            let next = index + 1 < joints.count ? joints[index + 1] : end
            context.fill(Path(CGRect(x: joint, y: deck.maxY - 2.5, width: next - joint, height: 2.5)), with: .color(look.shade))
        }
        context.fill(Path(CGRect(x: deck.minX, y: deck.maxY - 1, width: deck.width, height: 1)), with: .color(look.shade))
        for joint in joints {
            let clamp = CGRect(x: joint - 4, y: floor - 0.5, width: 8, height: Self.deck + 2)
            plate(clamp)
            context.stroke(Path(roundedRect: clamp, cornerRadius: 1.5), with: .color(look.shade), lineWidth: 0.8)
            context.fill(Path(ellipseIn: CGRect(x: joint - 1.3, y: clamp.midY - 1.3, width: 2.6, height: 2.6)), with: .color(look.shade))
        }

        // Rubber on both corners; the one at the open end stands a little above the platform.
        for (x, rise) in [(deck.minX - 3, 4.0), (deck.maxX - Self.bumper + 3, 0.0)] {
            let bumper = CGRect(x: x, y: floor - rise, width: Self.bumper, height: Self.deck + rise + 1.5)
            context.fill(Path(roundedRect: bumper, cornerRadius: 3), with: .color(look.rubber))
            context.fill(Path(ellipseIn: CGRect(x: bumper.midX - 1.2, y: floor + Self.deck / 2 - 1.2, width: 2.4, height: 2.4)),
                         with: .color(look.steel))
        }
    }

    /// A caster: the plate it is bolted on by, its fork and its wheel. `down` is how far it has come
    /// down from the platform, from 0 to 1.
    private func drawWheel(_ context: GraphicsContext, at x: Double, down: Double, under: Double, ground: Double, _ look: CartLook) {
        let size = 0.5 + 0.5 * down, radius = Self.wheel * size
        let axle = under + 3 + (ground - Self.wheel - under - 3) * down
        context.fill(Path(roundedRect: CGRect(x: x - 8, y: under, width: 16, height: 2.5), cornerRadius: 1), with: .color(look.steel))
        var fork = Path()
        fork.move(to: CGPoint(x: x - 6, y: under + 2.5))
        fork.addLine(to: CGPoint(x: x + 6, y: under + 2.5))
        fork.addLine(to: CGPoint(x: x + 2 * size, y: axle + 1.5 * size))
        fork.addLine(to: CGPoint(x: x - 2 * size, y: axle + 1.5 * size))
        fork.closeSubpath()
        func disc(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: axle - r, width: 2 * r, height: 2 * r)) }
        context.fill(disc(radius), with: .color(look.rubber))
        context.fill(disc(radius * 0.64), with: .color(look.rim))
        context.fill(fork, with: .color(look.steel))
        context.stroke(fork, with: .color(look.shade), lineWidth: 0.8)
        context.fill(disc(1.7 * size), with: .color(look.shade))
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
