import SwiftUI

/// The blind of the shop window. While it is down, the shadow of the assistant passes over it with the next books.
struct WindowBlind: View {
    let step: ShopService.Step?
    let season: Season
    let isNight: Bool
    /// The whole photograph, to be seen again where the twigs of the trees are in front of the glass.
    let photograph: Image
    let scale: Double

    /// The wooden rail along the lower edge, in points of the photograph: no shadow falls on it.
    private static let rail = 19.0

    var body: some View {
        let glass = WindowPlace.glass, size = CGSize(width: glass.width * scale, height: glass.height * scale)
        let isUp = step == nil || step == .up
        ZStack(alignment: .topLeading) {
            ZStack {
                Image(nsImage: Stage.photograph("WindowBlind")).resizable().interpolation(.high)
                ClerkShadow(walk: walk, laid: laid, scale: scale)
                    .padding(.bottom, Self.rail * scale)
                    .clipped()
            }
            .frame(width: size.width, height: size.height)
            .colorMultiply(isNight ? .white : Color(.sRGB, red: 0.96, green: 0.95, blue: 0.95))
            .shadow(color: .black.opacity(0.4), radius: 6 * scale, y: 3 * scale)
            .offset(y: isUp ? -size.height * 1.03 : 0)
            twigs(size)
                .opacity(step == nil ? 0 : 1)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: WindowPlace.glassRound * scale, topTrailingRadius: WindowPlace.glassRound * scale))
        .animation(step?.motion, value: step)
        .offset(x: glass.minX * scale, y: glass.minY * scale)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// From outside the window at the right, 0, by its middle, 1, to outside at the left, 2.
    private var walk: Double {
        switch step {
        case nil, .down: 0
        case .coming, .laying: 1
        case .leaving, .up: 2
        }
    }

    private var laid: Double { [.laying, .leaving, .up].contains(step) ? 1 : 0 }

    private func twigs(_ size: CGSize) -> some View {
        let picture = WindowPlace.picture, glass = WindowPlace.glass
        return photograph.frame(width: picture.width * scale, height: picture.height * scale)
            .offset(x: (picture.minX - glass.minX) * scale, y: (picture.minY - glass.minY) * scale)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .mask { Image(nsImage: Stage.photograph("WindowTwigs\(season.rawValue.capitalized)", "png")).resizable() }
    }
}

private extension ShopService.Step {
    var motion: Animation {
        switch self {
        case .down: .easeIn(duration: time)
        case .coming: .easeOut(duration: time)
        case .laying: .easeInOut(duration: time)
        case .leaving: .easeIn(duration: time)
        case .up: .easeInOut(duration: time)
        }
    }
}

/// A person with a pile of books, seen from the side as a shadow on cloth. Drawn in hundredths of a head's height, upwards
/// from the lower edge of the window.
private struct ClerkShadow: View, Animatable {
    var walk: Double
    /// How far the pile is on its way down, out of the hands.
    var laid: Double
    let scale: Double

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { .init(walk, laid) }
        set { (walk, laid) = (newValue.first, newValue.second) }
    }

    private static let shade = Color(.sRGB, red: 0.27, green: 0.17, blue: 0.10)
    /// Points of the photograph for a hundredth of a head, and how far outside the glass the walk begins and ends.
    private static let unit = 1.25, outside = 210.0
    /// Steps from the edge to the middle; each lifts the body a little.
    private static let paces = 4.0, lift = 5.0, stoop = 42.0, depth = 260.0

    var body: some View {
        Canvas { context, size in
            let unit = Self.unit * scale, reach = size.width / 2 + Self.outside * scale
            let up = Self.lift * abs(sin(walk * Self.paces * .pi)) - Self.stoop * sin(laid * .pi)
            context.translateBy(x: size.width / 2 + (1 - walk) * reach, y: size.height - up * unit)
            context.scaleBy(x: unit, y: -unit)
            // As one shadow: where an arm covers the body it is no darker.
            context.opacity = 0.62
            context.addFilter(.blur(radius: 4 * scale))
            context.drawLayer { layer in
                var pile = layer
                pile.translateBy(x: 0, y: -laid * Self.depth)
                Self.books.forEach { pile.fill(Path($0), with: .color(Self.shade)) }
                var arm = layer
                arm.opacity = 1 - laid
                arm.fill(Self.arm, with: .color(Self.shade))
                Self.person.forEach { layer.fill($0, with: .color(Self.shade)) }
            }
        }
        .blendMode(.multiply)
    }

    private static let books = [(-134, -34, 111, 19), (-130, -30, 132, 15), (-137, -38, 149, 23), (-128, -33, 174, 13), (-133, -40, 189, 19), (-126, -36, 210, 12)]
        .map { CGRect(x: $0.0, y: $0.2, width: $0.1 - $0.0, height: $0.3) }
    private static let person = [
        smooth([(-4, 262), (-11, 273), (-23, 275), (-33, 280), (-32, 289), (-36, 294), (-33, 298), (-37, 304), (-35, 309), (-47, 315), (-38, 330),
                (-36, 340), (-36, 352), (-28, 368), (-8, 381), (16, 383), (36, 374), (47, 356), (47, 334), (40, 314), (33, 300), (29, 285),
                (32, 262), (14, 250)]),
        smooth([(42, 368), (54, 376), (66, 369), (69, 355), (60, 344), (47, 346), (38, 357)]),
        smooth([(-2, 264), (-12, 250), (-21, 226), (-23, 195), (-19, 160), (-19, 120), (-23, 60), (-27, 0), (-28, -90), (64, -90), (60, 20),
                (61, 70), (54, 120), (52, 150), (59, 190), (62, 222), (54, 246), (34, 264), (16, 268)]),
    ]
    private static let arm = smooth([(44, 236), (58, 214), (58, 180), (50, 146), (36, 122), (4, 110), (-60, 104), (-100, 101), (-110, 108),
                                     (-102, 117), (-60, 121), (-8, 133), (12, 152), (20, 190), (26, 226)])

    /// A closed line that bends through all of the points.
    private static func smooth(_ points: [(Double, Double)]) -> Path {
        let at = { (n: Int) in points[(n + points.count) % points.count] }
        return Path { path in
            path.move(to: CGPoint(x: points[0].0, y: points[0].1))
            for n in points.indices {
                let (a, b, c, d) = (at(n - 1), at(n), at(n + 1), at(n + 2))
                path.addCurve(to: CGPoint(x: c.0, y: c.1), control1: CGPoint(x: b.0 + (c.0 - a.0) / 6, y: b.1 + (c.1 - a.1) / 6),
                              control2: CGPoint(x: c.0 - (d.0 - b.0) / 6, y: c.1 - (d.1 - b.1) / 6))
            }
        }
    }
}
