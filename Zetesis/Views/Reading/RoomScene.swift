import SwiftUI

/// What stands round the book in the reading room: a place, seen out of focus.
enum RoomScene: String, CaseIterable, Identifiable {
    case library, beach, room, evening, garden, plain, picture

    var id: String { rawValue }

    var name: String {
        switch self {
        case .library: String(localized: "Library")
        case .beach: String(localized: "Beach")
        case .room: String(localized: "Room")
        case .evening: String(localized: "Evening")
        case .garden: String(localized: "Garden")
        case .plain: String(localized: "Linen")
        case .picture: String(localized: "Your Picture")
        }
    }

    /// How far out of focus the place is, as a share of the room's shorter side.
    var blur: CGFloat {
        switch self {
        case .plain: 0
        case .picture: 0.022
        default: 0.0035
        }
    }

    /// How much the place is darkened, so that the page is the brightest thing in the room.
    var dim: Double {
        switch self {
        case .evening, .plain: 0
        case .picture: 0.12
        case .library: 0.06
        case .beach, .room, .garden: 0
        }
    }
}

/// The place round the book, filling whatever it is given.
struct RoomBackdrop: View {
    let scene: RoomScene
    /// The reader's own picture, when there is one.
    let picture: CGImage?

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            place
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .blur(radius: scene.blur * side, opaque: true)
                .overlay(Color.black.opacity(scene.dim))
                .overlay(RoomShade())
        }
    }

    private static let linen = LinearGradient(colors: [Color(.sRGB, red: 0.86, green: 0.857, blue: 0.85),
                                                       Color(.sRGB, red: 0.74, green: 0.737, blue: 0.73)],
                                              startPoint: .top, endPoint: .bottom)

    @ViewBuilder private var place: some View {
        switch scene {
        case .plain:
            Self.linen
        case .picture:
            if let picture {
                Image(decorative: picture, scale: 1).resizable().scaledToFill()
            } else {
                Self.linen
            }
        case .library, .beach, .room, .evening, .garden:
            Image(nsImage: Scenery.photograph(of: scene)).resizable().scaledToFill()
        }
    }
}

/// The corners of the room fall away into shadow.
private struct RoomShade: View {
    var body: some View {
        GeometryReader { geometry in
            RadialGradient(colors: [.clear, .black.opacity(0.22)], center: .center,
                           startRadius: min(geometry.size.width, geometry.size.height) * 0.45,
                           endRadius: max(geometry.size.width, geometry.size.height) * 0.75)
        }
        .allowsHitTesting(false)
    }
}

/// The reader's own picture for the room, made small: it is only ever seen out of focus.
enum RoomPicture {
    static let key = "roomPicture"
    private static let longestSide = 1600

    static func load(_ path: String) async -> CGImage? {
        guard !path.isEmpty else { return nil }
        return await Task.detached(priority: .utility) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: longestSide,
            ]
            guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }.value
    }

    /// Asks for a picture file; nil when the reader changes their mind.
    @MainActor static func choose() -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a picture to stand round the book.")
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}
