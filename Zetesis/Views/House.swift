import AppKit
import SwiftUI

/// The colours of the house. There are few: white and graphite, pale ash, steel, and one vermilion for what is chosen
/// or wants an answer. Nothing in it is golden; the covers bring the colours.
enum House {
    /// The one colour that calls. Brighter in a dark window, where it has to carry as far.
    static let accent = Color(nsColor: NSColor(name: "HouseAccent") { appearance in
        switch appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]) {
        // Increase Contrast, in System Settings.
        case .accessibilityHighContrastDarkAqua: NSColor(srgbRed: 1, green: 0.58, blue: 0.49, alpha: 1)
        case .accessibilityHighContrastAqua: NSColor(srgbRed: 0.62, green: 0.13, blue: 0.05, alpha: 1)
        case .darkAqua: NSColor(srgbRed: 0.94, green: 0.40, blue: 0.29, alpha: 1)
        default: NSColor(srgbRed: 0.80, green: 0.23, blue: 0.13, alpha: 1)
        }
    })
    /// Written on something pale, and on something dark.
    static let ink = Color(.sRGB, red: 0.11, green: 0.112, blue: 0.118), chalk = Color(.sRGB, red: 0.955, green: 0.953, blue: 0.945)
    /// What a dark window leaves of a photograph that has no picture of its own by night.
    static let dusk = Color(.sRGB, red: 0.72, green: 0.72, blue: 0.725)
    /// The edge of a frame of brushed steel, from its top to its foot.
    static let steel = [Color(.sRGB, red: 0.80, green: 0.81, blue: 0.82), Color(.sRGB, red: 0.58, green: 0.59, blue: 0.61),
                        Color(.sRGB, red: 0.71, green: 0.72, blue: 0.735)]

    /// What is written on the walls and the shelves of a room.
    static func ink(_ scheme: ColorScheme) -> Color { scheme == .dark ? chalk : ink }
}

/// A few words that lead somewhere: plain ones, underlined when the pointer is on them.
struct HouseLink: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(House.accent.opacity(configuration.isPressed ? 0.6 : 1))
            .underline(isHovered)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .pointerStyle(.link)
    }
}

extension ButtonStyle where Self == HouseLink {
    static var houseLink: HouseLink { HouseLink() }
}
