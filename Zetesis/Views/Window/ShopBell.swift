import SwiftUI

/// The steel bell on the wall of the shop: a ring, and the assistant brings the next books.
struct ShopBell: View {
    let plan: WindowPlan
    let isBusy: Bool
    /// Others may still come from the internet.
    let isLooking: Bool
    let rings: Int
    let isNight: Bool
    let scale: Double
    let ring: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isHovered = false

    /// Where the bell hangs from its arm, in its picture.
    private nonisolated static let hinge = UnitPoint(x: 0.5, y: 0.2)
    private static let night = Color(.sRGB, red: 0.72, green: 0.71, blue: 0.70)

    private var isEmpty: Bool { plan.isAll || isWaiting }
    private var isWaiting: Bool { !plan.hasNext && isLooking }

    var body: some View {
        let place = WindowPlace.bell, note = WindowPlace.bellNote
        Button(action: ring) {
            ZStack(alignment: .topLeading) {
                ZStack {
                    picture("WindowHook")
                    picture("WindowBell").keyframeAnimator(initialValue: 0.0, trigger: rings) { [reducesMotion] bell, angle in
                        bell.rotationEffect(.degrees(reducesMotion ? 0 : angle), anchor: Self.hinge)
                    } keyframes: { _ in
                        KeyframeTrack { for turn in [24.0, -20, 15, -10, 6, -3, 0] { CubicKeyframe(turn, duration: 0.17) } }
                    }
                    .rotationEffect(.degrees(isHovered && !isBusy && !isEmpty ? 5 : 0), anchor: Self.hinge)
                    .animation(.bouncy(duration: 0.35), value: isHovered)
                }
                .colorMultiply(isNight ? Self.night : .white)
                .frame(width: place.width * scale, height: place.height * scale)
                .offset(x: (place.minX - note.minX) * scale)
                words.frame(width: note.width * scale, height: note.height * scale, alignment: .top).offset(y: (note.minY - place.minY) * scale)
            }
            .frame(width: note.width * scale, height: (note.maxY - place.minY) * scale, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isEmpty)  // while the assistant works, a ring does nothing
        .keyboardShortcut("]", modifiers: .command)
        .onHover { isHovered = $0 }
        .help(plan.isAll ? "The window has every book Zetesis found for this topic" : "Ring, and the shop assistant brings the next books")
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .offset(x: note.minX * scale, y: place.minY * scale)
    }

    private func picture(_ name: String) -> some View { Image(nsImage: Stage.photograph(name, "png")).resizable().interpolation(.high) }

    private var value: Text {
        if isWaiting { Text("More books are on their way…") } else if plan.waiting == 0 { Text("That is all of them") } else { Text("\(plan.waiting) more") }
    }

    /// What a ring brings: after the last books, the first again.
    private var title: Text { plan.waiting == 0 ? Text("From the beginning") : Text("Next Books") }

    private var words: some View {
        VStack(spacing: 1 * scale) {
            if !isEmpty { title.font(ShopType.face(max(25 * scale, 13))) }
            value.font(ShopType.face(max(21 * scale, 11.5))).opacity(0.8)
        }
        .multilineTextAlignment(.center)
        .lineLimit(2).minimumScaleFactor(0.7)
        .foregroundStyle(isNight ? Color(hex: 0xF7F5F0) : Color(hex: 0x1D1E20))
    }
}
