import SwiftUI

/// The wall behind the carts and the ink of what is written on a shelf: limestone by day, walnut by night.
struct ShelfLook {
    let wall: [Color]
    let ink: Color

    init(_ scheme: ColorScheme) { self = scheme == .dark ? Self.dark : Self.light }

    private init(wall: [RGB], ink: RGB) { (self.wall, self.ink) = (wall.map(\.color), ink.color) }

    private static let light = ShelfLook(wall: [RGB(r: 0.905, g: 0.872, b: 0.815), RGB(r: 0.855, g: 0.816, b: 0.750)],
                                         ink: RGB(r: 0.20, g: 0.15, b: 0.11))
    private static let dark = ShelfLook(wall: [RGB(r: 0.190, g: 0.135, b: 0.098), RGB(r: 0.135, g: 0.094, b: 0.068)],
                                        ink: RGB(r: 0.95, g: 0.90, b: 0.82))
}

/// What frames a room and holds its words: the toolbar, the strips above and below, the pages beside it.
/// Of the colour of its walls, so that a room is one place up to the window's edge.
struct RoomTrim: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        environment.colorScheme == .dark ? .init(red: 0.115, green: 0.088, blue: 0.070) : .init(red: 0.968, green: 0.955, blue: 0.930)
    }
}

/// A card that lies on a room's trim: a passage, a setting, a step of the guide.
struct RoomCard: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let isDark = environment.colorScheme == .dark
        return .init(red: 1, green: isDark ? 0.96 : 1, blue: isDark ? 0.92 : 1, opacity: isDark ? 0.07 : 0.62)
    }
}
