import SwiftUI

/// The wall behind the rooms: lime brushed on by hand, with the sun of a tall window on it by day and a lamp's light at night.
struct RoomWall: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { room in
            Image(nsImage: Stage.photograph(colorScheme == .dark ? "RoomWallNight" : "RoomWallDay"))
                .resizable().interpolation(.high).scaledToFill()
                .frame(width: room.size.width, height: room.size.height, alignment: .top)
                .clipped()
        }
        .accessibilityHidden(true)
    }
}

/// The floor at the foot of that wall, for what stands on it.
struct RoomFloor: View {
    @Environment(\.colorScheme) private var colorScheme

    static let height = 180.0
    /// The photograph's own width at the scale of the furniture; a wider room has it larger.
    private static let width = 1440.0
    /// The wall in the photograph melts into the one behind it.
    private static let melting = 0.16

    var body: some View {
        Image(nsImage: Stage.photograph(colorScheme == .dark ? "RoomFloorNight" : "RoomFloorDay"))
            .resizable(resizingMode: .stretch).interpolation(.high)
            .frame(minWidth: Self.width, maxWidth: .infinity)
            .frame(height: Self.height)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: Self.melting)], startPoint: .top, endPoint: .bottom)
            }
            .accessibilityHidden(true)
    }
}

/// A photographed piece of furniture without its background, darker in a dark window.
struct RoomPiece: View {
    @Environment(\.colorScheme) private var colorScheme
    let name: String

    var body: some View {
        Image(nsImage: Stage.photograph(name, "png")).resizable().interpolation(.high)
            .colorMultiply(colorScheme == .dark ? House.dusk : .white)
            .accessibilityHidden(true)
    }
}

extension View {
    /// What floats over a room: glass where the system has it.
    @ViewBuilder
    func floating(in shape: some Shape = Capsule()) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape).overlay { shape.stroke(.primary.opacity(0.08), lineWidth: 0.5) }
        }
    }

    /// Buttons that stand on a wall or a photograph.
    @ViewBuilder
    func roomButtons() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass).buttonBorderShape(.capsule)
        } else {
            buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}
