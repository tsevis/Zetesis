import SwiftUI

/// What a cart's handle does with the books on it, all at once.
struct CartTotal {
    let title: LocalizedStringKey
    var help: LocalizedStringKey?
    /// The books it takes off the cart.
    let books: Set<Int64>
    /// They go to the shelves above the cart, where each has a place.
    var isShelved = false
    let run: () -> Void
}

/// The handle a cart is pushed by, on its closed end. While the cart waits the handle dips now and
/// then, as under a hand about to press it down and let the brakes go.
struct CartHandle: View {
    enum Mood {
        /// Nothing to do with the cart as a whole.
        case still
        /// The cart can be emptied: the handle dips now and then.
        case waiting
        /// The pointer is on it.
        case pointed
        /// Pressed down: the brakes are off.
        case pressed
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let mood: Mood

    static var size: CGSize { CartPicture.handle.size }
    /// Degrees the handle goes down when it is pressed, and when it only dips.
    private static let pressed = 13.0, dip = 6.0
    /// Seconds from one dip to the next. Counted from a fixed moment, so that drawing the handle again
    /// does not start a dip.
    private static let beat = 2.8
    private static let firstBeat = Date(timeIntervalSinceReferenceDate: 0)

    var body: some View {
        Group {
            if mood == .waiting && !reduceMotion {
                TimelineView(.periodic(from: Self.firstBeat, by: Self.beat)) { timeline in
                    Color.clear.keyframeAnimator(initialValue: 0.0, trigger: timeline.date) { _, degrees in
                        CartHandlePicture(degrees: degrees, isLit: false)
                    } keyframes: { _ in
                        CubicKeyframe(Self.dip, duration: 0.16)
                        SpringKeyframe(0, duration: 0.55, spring: .bouncy)
                    }
                }
            } else {
                CartHandlePicture(degrees: mood == .pressed ? Self.pressed : 0, isLit: mood == .pointed || mood == .pressed)
            }
        }
        .animation(.spring(duration: 0.25, bounce: 0.45), value: mood)
        .frame(width: Self.size.width, height: Self.size.height)
    }
}

/// Two brass tubes bent over to a grip of saddle leather, which lights up under the pointer. It is photographed
/// at every degree it goes down: its far tube turns about its own foot, which no turned picture shows.
struct CartHandlePicture: View, Animatable {
    @Environment(\.colorScheme) private var colorScheme
    var degrees: Double
    let isLit: Bool

    nonisolated var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    private var index: Int {
        let all = CartPicture.degrees
        return min(max(Int(degrees.rounded()), all.lowerBound), all.upperBound) - all.lowerBound
    }

    var body: some View {
        ZStack {
            Canvas { context, size in CartPicture.handle.draw(index, in: context, over: CGRect(origin: .zero, size: size)) }
                .colorMultiply(colorScheme == .dark ? CartPicture.dusk : .white)
            if isLit {
                Canvas { context, size in CartPicture.grip.draw(index, in: context, over: CGRect(origin: .zero, size: size)) }
                    .colorMultiply(.accentColor)
                    .shadow(color: .accentColor.opacity(0.8), radius: 5)
            }
        }
    }
}
