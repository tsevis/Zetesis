import SwiftUI

/// The greenhouse behind the papers, as it was photographed (Scripts/art/spaces/greenhouse.py): the panes over the bed,
/// with the bed at the foot of the room, or the earth under the plants.
struct Greenhouse: View {
    enum Part {
        case bench, bed
    }

    @Environment(\.colorScheme) private var colorScheme
    let part: Part

    /// The pictures' width for their height.
    private static let aspect = 1.6
    /// Of a picture's height: from its top to the earth under the wood, and from the wood to its foot under the panes.
    private static let ground = 0.278, foot = 0.085

    var body: some View {
        GeometryReader { room in
            Image(nsImage: Stage.photograph(name)).resizable().interpolation(.high).scaledToFill()
                .frame(width: room.size.width, height: room.size.height, alignment: part == .bench ? .bottom : .top)
                .clipped()
        }
        .accessibilityHidden(true)
    }

    private var name: String {
        switch (part, colorScheme) {
        case (.bench, .dark): "GreenhouseNight"
        case (.bench, _): "GreenhouseDay"
        case (.bed, .dark): "BedNight"
        case (.bed, _): "BedDay"
        }
    }

    /// Where the earth begins in a room of this size, from its top.
    static func ground(in room: CGSize) -> Double { height(in: room) * ground }

    /// How much of the room's foot the bed takes.
    static func foot(in room: CGSize) -> Double { height(in: room) * foot }

    private static func height(in room: CGSize) -> Double { max(room.height, room.width / aspect) }
}

extension View {
    /// A sheet that hangs before the panes.
    func hanging() -> some View {
        clipShape(RoundedRectangle(cornerRadius: 12))
            .background { RoundedRectangle(cornerRadius: 12).fill(RoomTrim()).shadow(color: .black.opacity(0.16), radius: 12, y: 5) }
    }
}
