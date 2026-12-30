import SwiftUI

/// Shows one room at a time and carries the person from one to the next. Each room stands in a view of its own, and Core
/// Animation moves those: SwiftUI would lay out both rooms anew for every step, and a room takes longer than a step to
/// be set up. Once a passage has begun, the main thread may be busy and nothing stops on the way.
struct RoomStage<Content: View>: NSViewRepresentable {
    let room: Room
    let way: Way
    let isStill: Bool
    @ViewBuilder let content: (Room) -> Content

    func makeNSView(context: Context) -> RoomStageView { RoomStageView() }

    func updateNSView(_ stage: RoomStageView, context: Context) {
        stage.show(room, AnyView(content(room).environment(\.self, context.environment)),
                   passage: Passage(way: way.last, isStill: isStill))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RoomStageView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

final class RoomStageView: NSView {
    private var room: Room?
    private var rooms: [Room: NSHostingView<AnyView>] = [:]
    private var current: NSHostingView<AnyView>?
    /// All that is seen on the way: the rooms, and what is passed by between two.
    private var pieces: [NSView] = []
    /// Counts the passages: only the end of the last one clears the stage.
    private var passages = 0

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The way is through the room one goes to, not through the one that is left.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview, let current, bounds.contains(convert(point, from: superview)) else { return nil }
        return current.hitTest(convert(point, from: superview))
    }

    override func layout() {
        super.layout()
        for view in pieces where view is NSHostingView<AnyView> { view.frame = bounds }
    }

    func show(_ next: Room, _ content: AnyView, passage: Passage) {
        if next == room, let current { return current.rootView = content }
        // Left before the way to it began: nobody has seen it.
        if let current, current.alphaValue == 0 { remove(current) }
        let left = pieces.contains { $0 === current } ? current : pieces.last { $0 is NSHostingView<AnyView> }
        let host = host(of: next, content)
        room = next
        current = host
        left?.setAccessibilityHidden(true)
        host.setAccessibilityHidden(false)
        passages += 1
        // Turned round on the way: it is still on the stage.
        guard !pieces.contains(where: { $0 === host }) else { return walk(from: left, to: host, passage) }
        pieces.append(host)
        host.frame = bounds
        addSubview(host)
        guard left != nil, window != nil, bounds.width > 0 else { return clear() }
        // Set up out of sight, and only then the walk begins.
        host.alphaValue = 0
        host.layoutSubtreeIfNeeded()
        let number = passages
        DispatchQueue.main.async { [weak self] in
            guard let self, number == passages else { return }
            host.alphaValue = 1
            walk(from: left, to: host, passage)
        }
    }

    /// A room one has been in stands ready; it is set up only the first time.
    private func host(of room: Room, _ content: AnyView) -> NSHostingView<AnyView> {
        if let host = rooms[room] {
            host.rootView = content
            return host
        }
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        rooms[room] = host
        return host
    }

    /// Moves all that is on the stage, from wherever it is now: a walk that is broken off goes on from there.
    private func walk(from left: NSView?, to host: NSView, _ passage: Passage) {
        let number = passages
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated { if let self, number == self.passages { self.clear() } }
        }
        if let step = passage.step(across: bounds.size) {
            let isBack = host.layer?.animation(forKey: Self.key) != nil, from = left.map(Self.offset) ?? .zero
            let start = isBack ? Self.offset(of: host) : CGPoint(x: from.x + step.width, y: from.y + step.height)
            for view in pieces where view !== host {
                let at = Self.offset(of: view)
                Self.move(view, from: at, to: CGPoint(x: at.x - start.x, y: at.y - start.y), passage)
            }
            if !isBack, let wall = passage.wall(in: bounds.size) {
                addSubview(wall)
                pieces.append(wall)
                Self.move(wall, from: start, to: .zero, passage)
            }
            Self.move(host, from: start, to: .zero, passage)
        } else {
            for view in pieces where view !== host { passage.fade(view, comes: false, key: Self.key) }
            passage.fade(host, comes: true, key: Self.key)
        }
        CATransaction.commit()
    }

    private static let key = "passage"

    /// Where a view is seen now, counted from its place.
    private static func offset(of view: NSView) -> CGPoint {
        guard let layer = view.layer, layer.animation(forKey: key) != nil, let seen = layer.presentation() else { return .zero }
        return CGPoint(x: seen.transform.m41, y: seen.transform.m42)
    }

    private static func move(_ view: NSView, from: CGPoint, to: CGPoint, _ passage: Passage) {
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = CATransform3DMakeTranslation(from.x, from.y, 0)
        animation.toValue = CATransform3DMakeTranslation(to.x, to.y, 0)
        passage.pace(animation)
        view.layer?.add(animation, forKey: key)
    }

    /// Off the stage, with nothing left on it of the way it went: a room is come back to.
    private func remove(_ view: NSView) {
        view.removeFromSuperview()
        view.layer?.removeAnimation(forKey: Self.key)
        view.alphaValue = 1
        pieces.removeAll { $0 === view }
    }

    /// Only the room one stands in is left.
    private func clear() {
        for view in pieces where view !== current { remove(view) }
        current?.layer?.removeAnimation(forKey: Self.key)
    }
}
