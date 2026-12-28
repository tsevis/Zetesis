import AppKit

/// The photographs of the reading room's places, made in Blender (Scripts/art/spaces) and seen a little
/// out of focus.
@MainActor
enum Scenery {
    /// Kept once read: a photograph is asked for at every drawing of the room.
    private static var read: [RoomScene: NSImage] = [:]

    /// The file of a place, without its extension; nil for a place that is not a photograph.
    static func file(of scene: RoomScene) -> String? {
        switch scene {
        case .library: "RoomLibrary"
        case .beach: "RoomBeach"
        case .room: "RoomRoom"
        case .evening: "RoomEvening"
        case .garden: "RoomGarden"
        case .plain, .picture: nil
        }
    }

    static func photograph(of scene: RoomScene) -> NSImage {
        if let image = read[scene] { return image }
        guard let file = file(of: scene) else { return NSImage() }
        let image = Brand.resource(file, "jpg")
        read[scene] = image
        return image
    }
}
