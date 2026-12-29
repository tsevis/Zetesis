import SwiftUI

/// The bays of a topic, as something to point at, click, drop books on and ask for: they are drawn by the wall itself.
struct RunView: View {
    @Environment(LibraryModel.self) private var model
    let run: LibraryHall.Run
    /// Where it is seen, in a view of this size.
    let frame: CGRect, size: CGSize
    let count: Int
    let style: LibraryStyle
    let point: (LibraryHall.Place?) -> Void
    let enter: (Int64?) -> Void
    let ask: (TopicTask) -> Void
    @State private var isHovered = false
    @State private var isTargeted = false

    private static let letters = 9.5...22.0
    /// The letters of a name to a centimetre of the wall, and the middle of its plate over the floor.
    private static let letter = 10.0, plate = 23.0
    /// Smaller than this, the rail has no room for how many books there are.
    private static let lowest = 46.0, rail = 46.0
    private static let edge = 10.0
    /// So far up its bay a plate follows the window's edge: higher it would hang among the plates over it.
    private static let highest = 0.5

    var body: some View {
        Rectangle().fill(.white.opacity(isHovered || isTargeted ? 0.09 : 0)).blendMode(.plusLighter)
            .overlay { if isTargeted { Rectangle().strokeBorder(Paper.thread, lineWidth: 3) } }
            .animation(.easeOut(duration: 0.18), value: isHovered || isTargeted)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let at) = phase {
                    isHovered = true
                    point(book(at: at))
                } else {
                    isHovered = false
                    point(nil)
                }
            }
            .gesture(SpatialTapGesture().onEnded { enter(book(at: $0.location)?.id) })
            .dropDestination(for: String.self) { items, _ in
                model.fileDropped(BookDrag.ids(in: items), under: run.topic)
            } isTargeted: { isTargeted = $0 }
            .contextMenu { TopicMenu(name: run.topic, ask: ask) }
            .overlay(alignment: .topLeading) { plate.position(middle).allowsHitTesting(false) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(Topic.displayName(run.topic)), \(count.formatted())"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { enter(nil) }
            .accessibilityHidden(!run.isFirst)
    }

    private var scale: Double { frame.height / HallPlan.storey }
    private var letters: Double { min(max(Self.letter * scale, Self.letters.lowerBound), Self.letters.upperBound) }

    private var plate: some View {
        HallPlate(style: style, name: Topic.displayName(run.topic), count: Self.rail * scale > Self.lowest ? count : nil,
                  waiting: run.isFirst ? model.cart(for: run.topic).count : 0, letters: letters, room: max(seen.width - Self.edge, 24))
    }

    /// The part of it that is in the window, from its own corner.
    private var seen: CGRect { frame.intersection(CGRect(origin: .zero, size: size)).offsetBy(dx: -frame.minX, dy: -frame.minY) }

    /// On its rail; when that is under the window's edge the name stays in sight, as long as half the bay does.
    private var middle: CGPoint {
        CGPoint(x: seen.midX, y: min(frame.height - Self.plate * scale, max(seen.maxY - letters * 2.4, frame.height * Self.highest)))
    }

    private func book(at point: CGPoint) -> LibraryHall.Place? {
        let place = CGPoint(x: run.frame.minX + point.x / scale, y: run.frame.minY + point.y / scale)
        return run.book(at: place)
    }
}
