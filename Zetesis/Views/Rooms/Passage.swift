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

    func pace(isStill: Bool) -> Animation {
        guard !isStill else { return .easeInOut(duration: 0.2) }
        return switch last {
        case .nearer, .farther: .smooth(duration: 0.5)
        case .left, .right: .timingCurve(0.45, 0.05, 0.2, 1, duration: 0.72)
        case .up, .down: .timingCurve(0.45, 0.05, 0.2, 1, duration: 0.72)
        case .toRoof, .fromRoof: .timingCurve(0.45, 0.05, 0.2, 1, duration: 0.95)
        }
    }
}

/// From one room to the next as one walks: past the wall between two doors, up over the roof, or by a floor.
/// From the library to the shelves, a few steps nearer.
struct Passage: Transition {
    let way: Way
    let room: Room
    /// Of the part of the window that shows the rooms.
    let size: CGSize
    let isStill: Bool
    private static let near = 1.18
    /// A little more than the longest of them takes.
    private static let over = Duration.milliseconds(1050)

    /// Waits until one stands in the room: what changes a room as it comes in cuts its way short.
    /// - Returns: false when the room was left meanwhile.
    static func isOver() async -> Bool { (try? await Task.sleep(for: over)) != nil }

    func body(content: Content, phase: TransitionPhase) -> some View {
        let isWalk = !isStill && Self.between(way.last) != nil
        content
            .overlay(alignment: .topLeading) { if isWalk { walls } }
            .scaleEffect(!phase.isIdentity && !isStill && !isWalk && room == .library ? Self.near : 1)
            .offset(isWalk ? offset(phase) : .zero)
            // A room that is walked out of stays as it is until it is out of sight.
            .opacity(phase.isIdentity || isWalk ? 1 : 0)
    }

    /// Where a room is before one comes to it, and after one has gone.
    private func offset(_ phase: TransitionPhase) -> CGSize {
        let steps = switch phase {
        case .willAppear: 1.0
        case .identity: 0.0
        case .didDisappear: -1.0
        }
        let far = Self.step(way.last), between = Self.between(way.last)?.thickness(size) ?? 0
        return CGSize(width: steps * far.width * (size.width + between), height: steps * far.height * (size.height + between))
    }

    /// To which side the next room is.
    private static func step(_ way: RoomPlan.Way) -> CGSize {
        switch way {
        case .right: CGSize(width: 1, height: 0)
        case .left: CGSize(width: -1, height: 0)
        case .down, .fromRoof: CGSize(width: 0, height: 1)
        case .up, .toRoof: CGSize(width: 0, height: -1)
        case .nearer, .farther: .zero
        }
    }

    private static func between(_ way: RoomPlan.Way) -> Between? {
        switch way {
        case .left, .right: .wall
        case .up, .down: .floor
        case .toRoof, .fromRoof: .roof
        case .nearer, .farther: nil
        }
    }

    /// What is passed by, on the side of the room that the other one is at. Outside the window but for the passage.
    @ViewBuilder
    private var walls: some View {
        if let between = Self.between(way.last) {
            let thick = between.thickness(size)
            switch between {
            case .wall:
                ForEach([-thick, size.width], id: \.self) { x in
                    BetweenRooms(between: between).frame(width: thick, height: size.height).offset(x: x)
                }
            case .floor, .roof:
                // The parapet is over the rooms only: the galaxy has nothing under it but that.
                ForEach(between == .roof ? [room == .galaxy ? size.height : -thick] : [-thick, size.height], id: \.self) { y in
                    BetweenRooms(between: between).frame(width: size.width, height: thick).offset(y: y)
                }
            }
        }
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
private struct BetweenRooms: View {
    let between: Between

    var body: some View {
        switch between {
        case .wall: photograph("PassageDoor", "jpg")
        case .floor: photograph("PassageStorey", "jpg")
        case .roof: photograph("PassageRoof", "png").background { SkyPainter.space }
        }
    }

    private func photograph(_ name: String, _ ext: String) -> some View {
        Image(nsImage: Stage.photograph(name, ext)).resizable().interpolation(.high).accessibilityHidden(true)
    }
}
