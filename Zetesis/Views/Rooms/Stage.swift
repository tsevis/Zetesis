import SwiftUI

/// The photographs of the rooms, made in Blender (Scripts/art/spaces) without anything on them.
@MainActor
enum Stage {
    private static var read: [String: NSImage] = [:]
    /// What a dark window leaves of a photograph's colour that has no picture of its own by night.
    static let dusk = Color(.sRGB, red: 0.68, green: 0.60, blue: 0.52)

    static func wood(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(.sRGB, red: 0.19, green: 0.125, blue: 0.08) : Color(.sRGB, red: 0.40, green: 0.26, blue: 0.165)
    }

    static func photograph(_ name: String, _ ext: String = "jpg") -> NSImage {
        if let image = read[name] { return image }
        let image = Brand.resource(name, ext)
        read[name] = image
        return image
    }
}
