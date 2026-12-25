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

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let mood: Mood

    static let size = CGSize(width: 48, height: 46)
    /// Where the handle stands on the cart, in its own frame; it turns about this point.
    static let foot = CGPoint(x: 7, y: 41)
    private static let grip = (from: CGPoint(x: 25, y: 10), to: CGPoint(x: 40, y: 10))
    /// Degrees the handle goes down when it is pressed, and when it only dips.
    private static let pressed = 13.0, dip = 6.0
    /// As thick as the post it stands on.
    private static let tube = 7.5
    /// Seconds from one dip to the next. Counted from a fixed moment, so that drawing the handle again
    /// does not start a dip.
    private static let beat = 2.8
    private static let firstBeat = Date(timeIntervalSinceReferenceDate: 0)

    var body: some View {
        let turn = UnitPoint(x: Self.foot.x / Self.size.width, y: Self.foot.y / Self.size.height)
        Group {
            if mood == .waiting && !reduceMotion {
                TimelineView(.periodic(from: Self.firstBeat, by: Self.beat)) { timeline in
                    arm.keyframeAnimator(initialValue: 0.0, trigger: timeline.date) { arm, degrees in
                        arm.rotationEffect(.degrees(degrees), anchor: turn)
                    } keyframes: { _ in
                        CubicKeyframe(Self.dip, duration: 0.16)
                        SpringKeyframe(0, duration: 0.55, spring: .bouncy)
                    }
                }
            } else {
                arm
            }
        }
        .rotationEffect(.degrees(mood == .pressed ? Self.pressed : 0), anchor: turn)
        .animation(.spring(duration: 0.25, bounce: 0.45), value: mood)
        .frame(width: Self.size.width, height: Self.size.height)
    }

    /// A steel tube bent over to a rubber grip, which lights up under the pointer.
    private var arm: some View {
        let look = CartLook(colorScheme), isLit = mood == .pointed || mood == .pressed
        return Canvas { context, _ in
            var arm = Path()
            arm.move(to: Self.foot)
            arm.addLine(to: CGPoint(x: Self.foot.x, y: 24))
            arm.addQuadCurve(to: CGPoint(x: 21, y: Self.grip.from.y), control: CGPoint(x: Self.foot.x, y: Self.grip.from.y))
            arm.addLine(to: Self.grip.to)
            let round = StrokeStyle(lineWidth: Self.tube, lineCap: .round, lineJoin: .round)
            context.stroke(arm, with: .color(look.shade), style: round)
            context.stroke(arm, with: .color(look.steel), style: StrokeStyle(lineWidth: Self.tube - 1.6, lineCap: .round, lineJoin: .round))
            context.stroke(arm.offsetBy(dx: -1, dy: -1), with: .color(look.shine),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))

            var grip = Path()
            grip.move(to: Self.grip.from)
            grip.addLine(to: Self.grip.to)
            if isLit {
                var glow = context
                glow.addFilter(.blur(radius: 4))
                glow.stroke(grip, with: .color(.accentColor.opacity(0.8)), style: StrokeStyle(lineWidth: 14, lineCap: .round))
            }
            context.stroke(grip, with: .color(isLit ? .accentColor : look.rubber), style: StrokeStyle(lineWidth: 10.5, lineCap: .round))
            var shine = Path()
            shine.move(to: CGPoint(x: Self.grip.from.x + 1, y: Self.grip.from.y - 2.6))
            shine.addLine(to: CGPoint(x: Self.grip.to.x - 1, y: Self.grip.to.y - 2.6))
            context.stroke(shine, with: .color(.white.opacity(isLit ? 0.4 : 0.22)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }
}
