import SwiftUI

/// Coming nearer to the shelves and going farther. While the hand moves, the shelves grow as a picture, like a map; the
/// books take their new places once it rests. To set them out at every step takes longer than a step.
/// It alone reads the distance the hand asks for, so that the shelves are not made anew by it.
struct ShelfNearing: ViewModifier {
    @AppStorage(ShelfZoom.key) private var asked = ShelfZoom.standard
    @State private var pinchStart: Double?
    /// The distance the books were set out for.
    let zoom: ShelfZoom
    let settle: (Double) -> Void

    /// How long the hand has to rest.
    private static let rest = Duration.milliseconds(150)

    func body(content: Content) -> some View {
        content
            .scaleEffect(zoom.enlargement(at: asked))
            .gesture(pinch)
            .task(id: asked) {
                guard asked != zoom.value, (try? await Task.sleep(for: Self.rest)) != nil else { return }
                settle(asked)
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? asked
                pinchStart = start
                let doublings: Double = log2(Double(value.magnification))
                asked = min(max(start + doublings / 3, 0), 1)
            }
            .onEnded { _ in pinchStart = nil }
    }
}
