import Foundation
import os

/// The new shoots that were found, kept per library, so that the catalogue is not asked at every visit. They say which
/// papers the person has: they stay on this Mac, and go when the person switches the internet off.
enum ShootStore {
    struct Kept: Codable, Sendable {
        let date: Date
        let shoots: [Shoot]
        /// How many of the library's papers the catalogue knew.
        let known: Int
    }

    private static let folder = LibraryLocation.supportFolder.appending(path: "Shoots", directoryHint: .isDirectory)
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "shoots")

    static func load(for library: URL) -> Kept? {
        guard let data = try? Data(contentsOf: file(for: library)) else { return nil }
        do {
            return try JSONDecoder().decode(Kept.self, from: data)
        } catch {
            log.error("the shoots could not be read: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func save(_ kept: Kept, for library: URL) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(kept).write(to: file(for: library), options: .atomic)
        } catch {
            log.error("the shoots could not be kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Forgets those of every library.
    static func forget() {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            log.error("the shoots could not be forgotten: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func file(for library: URL) -> URL { folder.appending(path: OpenWeb.name(of: library.standardizedFileURL) + ".json") }
}
