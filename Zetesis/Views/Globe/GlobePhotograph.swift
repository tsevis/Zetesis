import SwiftUI

/// The bench the globe stands on, as it was photographed (Scripts/art/spaces/globeroom.py) from the eye that sees the
/// globe whole. It comes nearer with the globe, until only the wall is left behind it.
struct GlobePhotograph: View {
    enum Part: String { case room = "GlobeRoom", stand = "GlobeStand" }

    @Environment(\.colorScheme) private var scheme
    let part: Part
    let camera: GlobeCamera

    /// The picture's sides, for the height of the view when the globe is seen whole.
    private static let wide = 2.5, tall = 1.25
    /// Nearer than this the wall would lose its grain.
    private static let nearest = 2.6

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size, scale = min(camera.closeness, Self.nearest)
            let height = size.height * Self.tall * scale, sunk = camera.middle(in: size).y - size.height / 2
            // Never so low that the picture ends inside the view.
            let low = min(max(sunk, 0), (height - size.height) / 2)
            ZStack {
                if part == .room { picture.frame(width: size.width, height: height) }
                if part == .room || camera.closeness < Self.nearest { picture.frame(width: size.height * Self.wide * scale, height: height) }
            }
            .position(x: size.width / 2, y: size.height / 2 + low)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var picture: some View {
        Image(nsImage: Stage.photograph(part.rawValue + (scheme == .dark ? "Night" : "Day"), part == .room ? "jpg" : "png"))
            .resizable().interpolation(.high)
    }
}
