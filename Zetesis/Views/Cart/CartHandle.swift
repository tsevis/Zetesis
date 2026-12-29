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

/// The handle a cart is pushed by, on its closed end. When a cart has come the handle dips a few times, as under
/// a hand about to press it down and let the brakes go; then it is still, so as not to draw the eye from the books.
struct CartHandle: View {
    enum Mood {
        /// Nothing to do with the cart as a whole.
        case still
        /// The cart can be emptied: the handle dips a few times.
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
    private static let beat = Duration.milliseconds(1600)
    private static let mostDips = 3
    @State private var dips = 0

    var body: some View {
        Group {
            if mood == .waiting && !reduceMotion {
                Color.clear.keyframeAnimator(initialValue: 0.0, trigger: dips) { _, degrees in
                    CartHandlePicture(degrees: degrees, isLit: false)
                } keyframes: { _ in
                    CubicKeyframe(Self.dip, duration: 0.16)
                    SpringKeyframe(0, duration: 0.55, spring: .bouncy)
                }
            } else {
                CartHandlePicture(degrees: mood == .pressed ? Self.pressed : 0, isLit: mood == .pointed || mood == .pressed)
            }
        }
        .animation(.spring(duration: 0.25, bounce: 0.45), value: mood)
        .frame(width: Self.size.width, height: Self.size.height)
        .task(id: mood == .waiting) {
            while mood == .waiting, dips < Self.mostDips {
                do { try await Task.sleep(for: Self.beat) } catch { return }
                dips += 1
            }
        }
    }
}

/// Two steel tubes bent over to a grip of saddle leather, which lights up under the pointer. It is photographed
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
                .colorMultiply(colorScheme == .dark ? House.dusk : .white)
            if isLit {
                Canvas { context, size in CartPicture.grip.draw(index, in: context, over: CGRect(origin: .zero, size: size)) }
                    .colorMultiply(House.accent)
                    .shadow(color: House.accent.opacity(0.8), radius: 5)
            }
        }
    }
}
