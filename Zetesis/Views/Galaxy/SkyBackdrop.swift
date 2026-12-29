import SwiftUI

/// The night behind the books' stars: the Milky Way, made in Blender. It is far off, so it moves and grows less than they do.
struct SkyBackdrop: View {
    let camera: SkyCamera

    /// Larger than the view, so that there is more of it to move to.
    private static let room = 1.3
    private static let follows = 0.05, grows = 0.1
    /// How much of its own light it keeps: the books shine over it.
    private static let light = 0.62

    var body: some View {
        GeometryReader { view in
            let size = view.size
            let grown = Self.room * min(max(pow(Double(camera.zoom), Self.grows), 0.9), 1.5)
            let most = CGSize(width: size.width * (grown - 1) / 2, height: size.height * (grown - 1) / 2)
            Image(nsImage: Stage.photograph("GalaxySky")).resizable().interpolation(.high).scaledToFill()
                .frame(width: size.width * grown, height: size.height * grown)
                .offset(x: moved(camera.centre.x, size.width, most.width), y: moved(camera.centre.y, size.height, most.height))
                .frame(width: size.width, height: size.height)
                .clipped()
                .opacity(Self.light)
        }
        .background(SkyPainter.space)
        .accessibilityHidden(true)
    }

    private func moved(_ centre: Float, _ side: Double, _ most: Double) -> Double {
        min(max(-Double(centre) * side * Self.follows * Double(camera.zoom).squareRoot(), -most), most)
    }
}
