import Foundation

/// The folders added to a library beside its first one. Each has a name, which the engine puts before the
/// paths of its files (EngineSwift/LibraryPlaces.swift): it is part of the books' keys, so once given it does not change.
enum FolderNames {
    /// `folders` with `folder` under a name of its own: not one already given, nor that of anything in
    /// the first folder (`taken`).
    static func adding(_ folder: URL, to folders: [String: String], taken: Set<String>) -> [String: String] {
        let base = folder.lastPathComponent
        let used = taken.union(folders.keys)
        let name = used.contains(base) ? (2...).lazy.map { "\(base) \($0)" }.first { !used.contains($0) } ?? base : base
        return folders.merging([name: folder.path(percentEncoded: false)]) { old, _ in old }
    }

    /// The file a path of the index names: in an added folder when it begins with that folder's name.
    static func url(_ relative: String, in library: URL, folders: [String: String]) -> URL {
        let parts = relative.split(separator: "/", maxSplits: 1)
        guard let name = parts.first, let folder = folders[String(name)] else { return library.appending(path: relative) }
        let base = URL(filePath: folder, directoryHint: .isDirectory)
        return parts.count == 2 ? base.appending(path: String(parts[1])) : base
    }

    /// The folder among `folders` that holds `folder`, is held by it, or is it: its books would be read twice.
    static func overlapping(_ folder: URL, with folders: [URL]) -> URL? {
        let new = parts(folder)
        return folders.first { other in
            let old = parts(other)
            return old.starts(with: new) || new.starts(with: old)
        }
    }

    private static func parts(_ url: URL) -> [String] { url.standardizedFileURL.resolvingSymlinksInPath().pathComponents }
}
