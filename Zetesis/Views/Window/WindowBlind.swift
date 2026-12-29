import SwiftUI

/// The blind of the shop window. While it is down, the shadow of the assistant passes over it with the next books.
struct WindowBlind: View {
    /// When the bell was rung; nil while the window is open.
    let began: Date?
    let season: Season
    let isNight: Bool
    /// The whole photograph, to be seen again where the twigs of the trees are in front of the glass.
    let photograph: Image
    let scale: Double

    /// The wooden rail along the lower edge, in points of the photograph: no shadow falls on it.
    private static let rail = 19.0
    /// How much of its own height the blind goes up, so that its shadow leaves the window too.
    private static let way = 1.03

    var body: some View {
        let glass = WindowPlace.glass, size = CGSize(width: glass.width * scale, height: glass.height * scale)
        ZStack(alignment: .topLeading) {
            // Always there, out of sight, so that the first ring does not wait for its picture.
            TimelineView(.animation(paused: began == nil)) { clock in
                cloth(size, at: began.map { clock.date.timeIntervalSince($0) } ?? 0)
            }
            twigs(size)
                .opacity(began == nil ? 0 : 1)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: WindowPlace.glassRound * scale, topTrailingRadius: WindowPlace.glassRound * scale))
        .offset(x: glass.minX * scale, y: glass.minY * scale)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func cloth(_ size: CGSize, at time: Double) -> some View {
        let play = began == nil ? nil : ClerkPlay.recorded
        let lift = (1 - (play?.drop(at: time) ?? 0)) * size.height * Self.way
        return ZStack {
            Image(nsImage: Stage.photograph("WindowBlind")).resizable().interpolation(.high)
            if let frame = play?.frame(at: time) {
                ClerkShadow(frame: frame, lift: lift, scale: scale)
                    .clipped()
                    .padding(.bottom, Self.rail * scale)
            }
        }
        .frame(width: size.width, height: size.height)
        .colorMultiply(isNight ? .white : Color(.sRGB, red: 0.96, green: 0.95, blue: 0.95))
        .shadow(color: .black.opacity(0.4), radius: 6 * scale, y: 3 * scale)
        .offset(y: -lift)
    }

    private func twigs(_ size: CGSize) -> some View {
        let picture = WindowPlace.picture, glass = WindowPlace.glass
        return photograph.frame(width: picture.width * scale, height: picture.height * scale)
            .offset(x: (picture.minX - glass.minX) * scale, y: (picture.minY - glass.minY) * scale)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .mask { Image(nsImage: Stage.photograph("WindowTwigs\(season.rawValue.capitalized)", "png")).resizable() }
    }
}

/// One frame of the shadow play on the cloth. The shadow stays where the light throws it while the cloth goes up.
private struct ClerkShadow: View {
    let frame: ClerkPlay.Frame
    /// How far up the cloth is, in points of the screen.
    let lift: Double
    let scale: Double

    private static let shade = Color(.sRGB, red: 0.16, green: 0.16, blue: 0.165)
    private static let depth = 0.58
    /// How soft the edge is, in points of the photograph, far from the cloth and near it.
    private static let far = 3.0, near = 1.8

    var body: some View {
        Canvas { context, _ in
            context.translateBy(x: 0, y: lift)
            context.scaleBy(x: scale, y: scale)
            Self.draw(frame.whole, soft: Self.far * scale, in: context)
            Self.draw(frame.near, soft: Self.near * scale, in: context)
        }
        // One tone for everything: an arm that covers the body makes it no darker.
        .opacity(Self.depth)
        .blendMode(.multiply)
    }

    private static func draw(_ rings: [[CGPoint]], soft: Double, in context: GraphicsContext) {
        var part = context
        part.addFilter(.blur(radius: soft))
        part.fill(Path { path in
            for ring in rings {
                path.addLines(ring)
                path.closeSubpath()
            }
        }, with: .color(shade), style: FillStyle(eoFill: true))
    }
}
