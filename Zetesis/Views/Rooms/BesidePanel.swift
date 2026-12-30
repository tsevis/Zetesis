import SwiftUI

/// A room with what was chosen in it told of at its right, under the one bar of the window. The system's inspector
/// parts that bar in two and pushes what stands in it out of sight, the search field first.
struct BesidePanel<Room: View, Beside: View>: View {
    let isOpen: Bool
    @ViewBuilder let room: Room
    @ViewBuilder let beside: Beside
    @AppStorage("besideWidth") private var width = Self.usual
    /// How wide it was when its edge was taken hold of.
    @State private var held: Double?
    /// The page slides over the room, which makes way once, when it has come: to set a room out anew at every step of the
    /// way takes longer than a step.
    @State private var isSettled = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// Seconds the page takes to come or to go.
    private static var sliding: Double { 0.22 }

    private static var usual: Double { 420 }
    private static var widths: ClosedRange<Double> { 320...620 }
    /// The room keeps at least this much of the window.
    private static var leastRoom: Double { 480 }
    private static var grip: Double { 9 }

    var body: some View {
        GeometryReader { window in
            let shown = min(width, max(window.size.width - Self.leastRoom, Self.widths.lowerBound))
            ZStack(alignment: .trailing) {
                room.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.trailing, isOpen && isSettled ? shown : 0)
                ZStack(alignment: .trailing) {
                    if isOpen {
                        beside
                            .frame(width: shown, alignment: .leading)
                            .frame(maxHeight: .infinity)
                            // Not under the bar: what scrolls there would be drawn over it.
                            .background(RoomTrim(), ignoresSafeAreaEdges: [])
                            .clipped()
                            // Not a Divider: alone in an overlay it lies across the page.
                            .overlay(alignment: .leading) { Rectangle().fill(.separator).frame(width: 1) }
                            .overlay(alignment: .leading) { edge(shown) }
                            .transition(reducesMotion ? .opacity : .move(edge: .trailing))
                    }
                }
                .animation(.easeOut(duration: Self.sliding), value: isOpen)
            }
        }
        .task(id: isOpen) {
            if isOpen, !isSettled { try? await Task.sleep(for: .seconds(Self.sliding)) }
            if !Task.isCancelled { isSettled = isOpen }
        }
    }

    private func edge(_ shown: Double) -> some View {
        Color.clear
            .frame(width: Self.grip)
            .contentShape(Rectangle())
            .offset(x: -Self.grip / 2)
            .pointerStyle(.columnResize)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let from = held ?? shown
                    held = from
                    width = min(max(from - drag.translation.width, Self.widths.lowerBound), Self.widths.upperBound)
                }
                .onEnded { _ in held = nil })
            .accessibilityHidden(true)
    }
}

extension View {
    /// The content of a page beside a room, with its margins.
    func besidePage() -> some View { padding(20).besideWidth() }

    /// As wide as the page and no wider. Something that does not fit is cut at its end: a scrolling page would set it in the
    /// middle, and cut the first letters of every line.
    func besideWidth() -> some View { frame(minWidth: 0, maxWidth: .infinity, alignment: .leading) }
}
