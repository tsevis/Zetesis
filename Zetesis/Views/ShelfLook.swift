import SwiftUI

/// The wall behind the carts and the ink of what is written on a shelf: white by day, graphite by night.
struct ShelfLook {
    let wall: [Color]
    let ink: Color

    init(_ scheme: ColorScheme) { self = scheme == .dark ? Self.dark : Self.light }

    private init(wall: [RGB], ink: RGB) { (self.wall, self.ink) = (wall.map(\.color), ink.color) }

    private static let light = ShelfLook(wall: [RGB(r: 0.932, g: 0.930, b: 0.922), RGB(r: 0.880, g: 0.877, b: 0.868)],
                                         ink: RGB(r: 0.11, g: 0.112, b: 0.118))
    private static let dark = ShelfLook(wall: [RGB(r: 0.150, g: 0.152, b: 0.158), RGB(r: 0.108, g: 0.110, b: 0.115)],
                                        ink: RGB(r: 0.955, g: 0.953, b: 0.945))
}

/// What frames a room and holds its words: the toolbar, the strips above and below, the pages beside it.
/// Of the colour of its walls, so that a room is one place up to the window's edge.
struct RoomTrim: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        environment.colorScheme == .dark ? .init(red: 0.092, green: 0.093, blue: 0.098) : .init(red: 0.976, green: 0.975, blue: 0.971)
    }
}

/// A card that lies on a room's trim: a passage, a setting, a step of the guide.
struct RoomCard: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let isDark = environment.colorScheme == .dark
        return .init(red: 1, green: 1, blue: 1, opacity: isDark ? 0.07 : 0.8)
    }
}
