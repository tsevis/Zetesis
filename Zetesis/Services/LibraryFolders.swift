import Foundation

/// The folders added to each library beside its first one, by the names FolderNames gave them.
enum LibraryFolders {
    private static let key = "libraryFolders"

    static func load(for library: URL) -> [String: String] {
        let all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String: String]]
        return all?[id(of: library)] ?? [:]
    }

    /// The added folders, in the order of their names.
    static func urls(for library: URL) -> [URL] {
        load(for: library).sorted { $0.key < $1.key }.map { URL(filePath: $0.value, directoryHint: .isDirectory) }
    }

    /// Keeps `folders` as the added ones. Those already there keep their names, and with them their topics.
    static func set(_ folders: [URL], for library: URL) {
        let paths = Set(folders.map { $0.path(percentEncoded: false) })
        let kept = load(for: library).filter { paths.contains($0.value) }
        let taken = Set((try? FileManager.default.contentsOfDirectory(atPath: library.path)) ?? [])
        let named = folders.filter { !kept.values.contains($0.path(percentEncoded: false)) }
            .reduce(kept) { FolderNames.adding($1, to: $0, taken: taken) }
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String: String]] ?? [:]
        all[id(of: library)] = named
        UserDefaults.standard.set(all, forKey: key)
    }

    private static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }
}
