import SwiftUI

/// Which group of copies is being spoken about, and from where. Kept apart from the shelves' own
/// state, so that pointing at a group draws only the balloon again.
@MainActor @Observable
final class CopyBalloonDesk {
    /// The space the balloon and what it points at are measured in.
    nonisolated static let space = "copies"
    /// The pointer may be off the copies and the balloon for this long: it is on its way from one to the other.
    static let linger: Duration = .milliseconds(400)

    struct Shown: Equatable {
        let group: LibraryReport.DuplicateGroup
        /// The copies it stands over.
        let anchor: CGRect
        /// Where along the window its tail ends.
        let tail: Double
    }

    private(set) var shown: Shown?
    @ObservationIgnored private var isOverBalloon = false
    @ObservationIgnored private var closing: Task<Void, Never>?

    func point(at group: LibraryReport.DuplicateGroup, anchor: CGRect, tail: Double) {
        stay()
        // A balloon that is up stays where it is while the pointer moves over its copies.
        if shown?.group != group { shown = Shown(group: group, anchor: anchor, tail: tail) }
    }

    /// Every shelf the pointer is not on says so, and says it again as the pointer moves: the wait is
    /// not started again while it runs.
    func leave() {
        guard shown != nil, closing == nil else { return }
        closing = Task {
            try? await Task.sleep(for: Self.linger)
            guard !Task.isCancelled else { return }
            closing = nil
            if !isOverBalloon { shown = nil }
        }
    }

    func over(_ isOver: Bool) {
        isOverBalloon = isOver
        if isOver { stay() } else { leave() }
    }

    func close() {
        stay()
        (shown, isOverBalloon) = (nil, false)
    }

    private func stay() {
        closing?.cancel()
        closing = nil
    }
}

/// Lays the balloon over the shelves, above the copies it speaks about, or under them near the top.
struct CopyBalloonLayer: View {
    let desk: CopyBalloonDesk
    @State private var size = CGSize.zero
    private static let edge = 10.0

    var body: some View {
        GeometryReader { area in
            if let shown = desk.shown {
                let isAbove = shown.anchor.minY - size.height - Self.edge > 0 || shown.anchor.maxY + size.height > area.size.height
                let x = min(max(shown.anchor.midX - size.width / 2, Self.edge), max(area.size.width - size.width - Self.edge, Self.edge))
                let y = isAbove ? max(shown.anchor.minY - size.height + 4, 2) : shown.anchor.maxY - 4
                CopyBalloon(group: shown.group, tail: shown.tail - x, isAbove: isAbove) { desk.close() }
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                    .onHover { desk.over($0) }
                    .offset(x: x, y: y)
                    // Not shown before it has been measured, or it would jump into place.
                    .opacity(size == .zero ? 0 : 1)
                    .id(shown.group)
                    .transition(.scale(scale: 0.92, anchor: isAbove ? .bottom : .top).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.16), value: desk.shown?.group)
    }
}

/// A speech balloon: it says what the copies are to one another, shows what their files tell, and
/// names the one to keep.
struct CopyBalloon: View {
    let group: LibraryReport.DuplicateGroup
    /// From the balloon's left side to the point of its tail.
    let tail: Double
    let isAbove: Bool
    let done: () -> Void

    var body: some View {
        CopyReport(group: group, done: done)
            .padding(14)
            .padding(isAbove ? .bottom : .top, BalloonShape.tailHeight)
            .background {
                BalloonShape(tail: tail, isAbove: isAbove)
                    .fill(Color(nsColor: .textBackgroundColor))
                    .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
            }
            .overlay { BalloonShape(tail: tail, isAbove: isAbove).stroke(.primary.opacity(0.8), lineWidth: 1.5) }
            .fixedSize()
    }
}

/// A rounded box with a tail towards whoever speaks.
struct BalloonShape: Shape {
    let tail: Double
    let isAbove: Bool
    static let tailHeight = 13.0
    private static let radius = 14.0, tailWidth = 20.0

    func path(in rect: CGRect) -> Path {
        let box = CGRect(x: rect.minX, y: rect.minY + (isAbove ? 0 : Self.tailHeight), width: rect.width,
                         height: rect.height - Self.tailHeight)
        let reach = Self.radius + Self.tailWidth / 2 + 2
        let x = min(max(rect.minX + tail, rect.minX + reach), rect.maxX - reach)
        let base = isAbove ? box.maxY : box.minY, tip = isAbove ? rect.maxY : rect.minY
        var path = Path(roundedRect: box, cornerRadius: Self.radius, style: .continuous)
        var point = Path()
        point.move(to: CGPoint(x: x - Self.tailWidth / 2, y: base))
        // The tail leans towards the speaker when the balloon could not stand right over them.
        point.addLine(to: CGPoint(x: min(max(rect.minX + tail, x - Self.tailWidth), x + Self.tailWidth), y: tip))
        point.addLine(to: CGPoint(x: x + Self.tailWidth / 2, y: base))
        point.closeSubpath()
        path = path.union(point)
        return path
    }
}
