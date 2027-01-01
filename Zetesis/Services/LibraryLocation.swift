import Foundation

/// Where things are: the library folder the user chose, and the index the engine keeps for it.
enum LibraryLocation {
    static let supportFolder = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/Zetesis", directoryHint: .isDirectory)
    /// What the saves of notes have under way.
    static let noteDrafts = NoteDrafts(folder: supportFolder.appending(path: "Notes under way", directoryHint: .isDirectory))
    static let log = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/Zetesis.log")
    private static let libraryKey = "libraryPath"
    private static let topicFoldersKey = "topicFolders"
    /// Folder names the engine uses for topic symlinks inside a library (EngineSwift/TopicFolders.swift).
    static let topicFolderNames = ["_ΘΕΜΑΤΑ", "_Topics"]

    static var library: URL? {
        get { UserDefaults.standard.string(forKey: libraryKey).map { URL(filePath: $0, directoryHint: .isDirectory) } }
        set { UserDefaults.standard.set(newValue?.path(percentEncoded: false), forKey: libraryKey) }
    }

    /// Whether the engine keeps a folder of topic symlinks inside the library. Until the user says,
    /// it does so only where such a folder is already there.
    static func keepsTopicFolders(in library: URL) -> Bool {
        if let chosen = UserDefaults.standard.object(forKey: topicFoldersKey) as? Bool { return chosen }
        return topicFolderNames.contains { FileManager.default.fileExists(atPath: library.appending(path: $0).path) }
    }

    static func setKeepsTopicFolders(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: topicFoldersKey)
    }

    /// The index in use for `library`, found through the pointer file the engine writes next to it
    /// (EngineSwift/EngineHome.swift), so the app never has to agree with the engine on how paths hash.
    static func index(for library: URL) -> URL? {
        guard let (_, info) = pointer(for: library) else { return nil }
        let db = supportFolder.appending(path: info.db)
        return FileManager.default.fileExists(atPath: db.path) ? db : nil
    }

    /// The vectors of the library's books (EngineSwift/EngineHome.swift), named after the pointer file.
    static func bookVectors(for library: URL) -> URL? {
        guard let (file, _) = pointer(for: library) else { return nil }
        let db = file.deletingPathExtension().appendingPathExtension("vectors.db")
        return FileManager.default.fileExists(atPath: db.path) ? db : nil
    }

    /// What the library lacks and has twice (EngineSwift/LibraryReport.swift), named after the pointer file.
    static func report(for library: URL) -> URL? {
        guard let (file, _) = pointer(for: library) else { return nil }
        let report = file.deletingPathExtension().appendingPathExtension("report.json")
        return FileManager.default.fileExists(atPath: report.path) ? report : nil
    }

    /// Which of the library's items are papers (EngineSwift/Papers.swift), named after the pointer file.
    static func papers(for library: URL) -> URL? {
        guard let (file, _) = pointer(for: library) else { return nil }
        let papers = file.deletingPathExtension().appendingPathExtension("papers.json")
        return FileManager.default.fileExists(atPath: papers.path) ? papers : nil
    }

    private static func pointer(for library: URL) -> (file: URL, info: Pointer)? {
        let wanted = normalized(library)
        let files = (try? FileManager.default.contentsOfDirectory(at: supportFolder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let info = try? JSONDecoder().decode(Pointer.self, from: data),
                  normalized(URL(filePath: info.library)) == wanted else { continue }
            return (file, info)
        }
        return nil
    }

    static func url(_ relative: String, in library: URL) -> URL {
        FolderNames.url(relative, in: library, folders: LibraryFolders.load(for: library))
    }

    private static func normalized(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private struct Pointer: Decodable {
        let db: String
        let library: String
    }
}
