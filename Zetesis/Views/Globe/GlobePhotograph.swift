import SwiftUI

/// The bench the globe stands on, as it was photographed (Scripts/art/spaces/globeroom.py) from the eye that sees the
/// globe whole. It comes nearer with the globe, until only the wall is left behind it.
struct GlobePhotograph: View {
    enum Part: String { case room = "GlobeRoom", stand = "GlobeStand" }

    @Environment(\.colorScheme) private var scheme
    let part: Part
    let camera: GlobeCamera

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size, bench = GlobeBench(camera, in: size)
            ZStack {
                if part == .room { picture.frame(width: size.width, height: bench.height) }
                if part == .room || bench.hasStand { picture.frame(width: bench.width, height: bench.height) }
            }
            .position(bench.middle)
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
