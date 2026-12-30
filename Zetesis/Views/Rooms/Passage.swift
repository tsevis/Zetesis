import SwiftUI

/// Which way the last step between rooms went. Not observed: a room that leaves asks it as it goes.
@MainActor
final class Way {
    private var room: Room?
    private(set) var last = RoomPlan.Way.right

    /// - Parameter setOff: called with the room that is left, when its books come along.
    func lead(to next: Room, isStill: Bool, hasStars: Bool, setOff: @escaping @MainActor (Room) -> Void) {
        guard next != room else { return }
        if let room {
            last = RoomPlan.way(from: room, to: next, hasStars: hasStars)
            // After this drawing of the view: books set off are a change of its state.
            if BookJourney.joins(room, next), !isStill { Task { setOff(room) } }
        }
        room = next
    }
}

/// From one room to the next as one walks: past the wall between two doors, up over the roof, or by a floor.
/// From the library to the shelves, a few steps nearer.
@MainActor
struct Passage {
    let way: RoomPlan.Way
    let isStill: Bool
    private static let near = 1.18
    /// A little more than the longest of them takes.
    private static let over = Duration.milliseconds(660)

    /// Waits until one stands in the room, for what is not needed before.
    /// - Returns: false when the room was left meanwhile.
    static func isOver() async -> Bool { (try? await Task.sleep(for: over)) != nil }

    /// How far off the next room is, with what lies between. Nil: one does not walk there.
    func step(across size: CGSize) -> CGSize? {
        guard !isStill, let between else { return nil }
        let thick = between.thickness(size)
        return switch way {
        case .right: CGSize(width: size.width + thick, height: 0)
        case .left: CGSize(width: -size.width - thick, height: 0)
        case .down, .fromRoof: CGSize(width: 0, height: size.height + thick)
        case .up, .toRoof: CGSize(width: 0, height: -size.height - thick)
        case .nearer, .farther: nil
        }
    }

    private var between: Between? {
        switch way {
        case .left, .right: .wall
        case .up, .down: .floor
        case .toRoof, .fromRoof: .roof
        case .nearer, .farther: nil
        }
    }

    /// What is passed by, at the side of the next room that one comes from.
    func wall(in size: CGSize) -> NSView? {
        guard let between else { return nil }
        let thick = between.thickness(size)
        let frame = switch way {
        case .right: CGRect(x: -thick, y: 0, width: thick, height: size.height)
        case .left: CGRect(x: size.width, y: 0, width: thick, height: size.height)
        case .down, .fromRoof: CGRect(x: 0, y: -thick, width: size.width, height: thick)
        default: CGRect(x: 0, y: size.height, width: size.width, height: thick)
        }
        return RoomWallBetween(between, frame: frame)
    }

    private var duration: Double {
        guard !isStill else { return 0.2 }
        return switch way {
        case .nearer, .farther: 0.38
        case .left, .right, .up, .down: 0.44
        case .toRoof, .fromRoof: 0.6
        }
    }

    /// It stays where it came to, until the stage is cleared.
    func pace(_ animation: CAAnimation) {
        animation.duration = duration
        animation.timingFunction = between == nil || isStill ? CAMediaTimingFunction(name: .easeInEaseOut) : CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.2, 1)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
    }

    /// Comes or goes where it stands, the library a little nearer.
    func fade(_ view: NSView, comes: Bool, key: String) {
        guard let layer = view.layer else { return }
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = layer.animation(forKey: key) == nil ? (comes ? 0 : 1) : layer.presentation()?.opacity
        opacity.toValue = comes ? 1 : 0
        let group = CAAnimationGroup()
        group.animations = [opacity]
        if !isStill, comes == (way == .farther) {
            let size = view.bounds.size, scale = CABasicAnimation(keyPath: "transform")
            let near = CATransform3DTranslate(CATransform3DMakeScale(Self.near, Self.near, 1), size.width * (1 / Self.near - 1) / 2, size.height * (1 / Self.near - 1) / 2, 0)
            scale.fromValue = comes ? near : CATransform3DIdentity
            scale.toValue = comes ? CATransform3DIdentity : near
            group.animations?.append(scale)
        }
        for animation in group.animations ?? [] { pace(animation) }
        pace(group)
        layer.add(group, forKey: key)
    }
}

/// The part of the house that lies between two rooms.
private enum Between {
    case wall, floor, roof

    /// How thick it is in a window of this size: as it was photographed, with the height of a room for that of the window.
    func thickness(_ size: CGSize) -> Double {
        switch self {
        case .wall: size.height * 0.832 / 3.2
        case .floor: max(size.width * 0.5 / 4, 120)
        case .roof: max(size.width * 0.8 / 4, 190)
        }
    }
}

/// Its photograph: the wall between two doors, the boards of a floor over a ceiling, or the parapet against the sky.
final class RoomWallBetween: NSView {
    fileprivate init(_ between: Between, frame: CGRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resize
        let photograph = switch between {
        case .wall: Stage.photograph("PassageDoor", "jpg")
        case .floor: Stage.photograph("PassageStorey", "jpg")
        case .roof: Stage.photograph("PassageRoof", "png")
        }
        layer?.contents = photograph.cgImage(forProposedRect: nil, context: nil, hints: nil)
        if between == .roof { layer?.backgroundColor = NSColor(SkyPainter.space).cgColor }
        setAccessibilityHidden(true)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
