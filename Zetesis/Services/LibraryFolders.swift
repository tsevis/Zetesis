import Foundation

/// The folders added to each library beside its first one, by the names FolderNames gave them.
enum LibraryFolders {
    static func load(for library: URL) -> [String: String] { DecisionStore.standard.load(.folders, for: library) ?? [:] }

    /// There are none, or they can be read. An update that did not know of them would take their books for removed.
    static func areKnown(for library: URL) -> Bool { !DecisionStore.standard.unreadable(for: library).contains(.folders) }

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
        DecisionStore.standard.keep(named, as: .folders, for: library)
    }
}
