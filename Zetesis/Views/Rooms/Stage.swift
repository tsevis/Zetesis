import SwiftUI

/// The photographs of the rooms, made in Blender (Scripts/art/spaces) without anything on them.
@MainActor
enum Stage {
    private static var read: [String: NSImage] = [:]

    static func wood(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(.sRGB, red: 0.17, green: 0.165, blue: 0.16) : Color(.sRGB, red: 0.80, green: 0.765, blue: 0.71)
    }

    static func photograph(_ name: String, _ ext: String = "jpg") -> NSImage {
        if let image = read[name] { return image }
        let image = Brand.resource(name, ext)
        read[name] = image
        return image
    }

    /// Reads the photographs of the rooms one has not been in yet, away from the main thread: a large one takes longer
    /// than a step of the walk into its room.
    static func prepare(_ scheme: ColorScheme) async {
        let light = scheme == .dark ? "Night" : "Day", season = Season(.now).rawValue.capitalized
        let rooms = ["Shelf", "RoomWall", "RoomFloor", "Rack", "Window\(season)", "RoundTable", "RoomRest", "CourseBoard", "CourseLedge", "GlobeRoom"].map { ($0 + light, "jpg") } + [("GlobeStand" + light, "png")]
        let between = [("PassageDoor", "jpg"), ("PassageStorey", "jpg"), ("PassageRoof", "png")]
        for (name, ext) in between + rooms where read[name] == nil {
            guard !Task.isCancelled, let file = Brand.file(name, ext) else { continue }
            let made = await Task.detached(priority: .utility) { decoded(file) }.value
            // The room may have been entered meanwhile.
            if let made, read[name] == nil { read[name] = NSImage(cgImage: made, size: NSSize(width: made.width, height: made.height)) }
        }
    }

    nonisolated static func decoded(_ file: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
