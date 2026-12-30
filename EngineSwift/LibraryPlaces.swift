import Foundation

/// Where a book's files are, in a library of one folder or of several (Engine/places.py). Every path of the
/// inventory is relative to the library's folder, or "<name>/<path>" in one of the folders added to it.
struct LibraryPlaces: Sendable {
    struct NotUnderstood: LocalizedError {
        var errorDescription: String? { "ZETESIS_FOLDERS is not a list of names and folders" }
    }

    let library: PosixPath
    private let added: [(name: ExactText, folder: PosixPath)]

    /// added: ZETESIS_FOLDERS, a JSON object of names and paths.
    init(library: PosixPath, added: String?) throws {
        self.library = library
        guard let added, !added.isEmpty else { self.added = []; return }
        guard let named = try JSONReader.read(Data(added.utf8)).object else { throw NotUnderstood() }
        self.added = try named.keys.map { name in
            guard let path = named[name]?.string else { throw NotUnderstood() }
            return (name, PosixPath(path))
        }
    }

    var names: [String] { added.map(\.name.string) }
    /// The folders added to the library's own.
    var all: [PosixPath] { added.map(\.folder) }

    func isAdded(_ name: ExactText) -> Bool { added.contains { $0.name == name } }

    /// The path is in an added folder that cannot be reached now (its disk is not connected).
    func isAway(_ path: String) -> Bool {
        guard let first = PosixPath(path).parts.first, let folder = added.first(where: { $0.name == first })?.folder else { return false }
        return !folder.isFolder
    }

    /// The file or folder that a path of the inventory names.
    func place(_ path: String) -> PosixPath {
        let path = PosixPath(path)
        guard !path.isAbsolute, let first = path.parts.first, let folder = added.first(where: { $0.name == first })?.folder
        else { return library / path }
        return PosixPath(isAbsolute: folder.isAbsolute, parts: folder.parts + path.parts.dropFirst())
    }

    /// The inventory's path of a file: the reverse of place(). Nil when the file is in no folder of the library.
    func relative(_ file: PosixPath) -> String? {
        for (name, folder) in added {
            if let inside = file.relative(to: folder) { return PosixPath(isAbsolute: false, parts: [name] + inside.parts).text }
        }
        return file.relative(to: library)?.text
    }

    /// False for a link that leads out of the library's folders, or nowhere: it could name any file the person
    /// can read, whose text would then be indexed, shown and quoted as a book's.
    func holds(_ file: PosixPath) -> Bool {
        guard file.isLink else { return true }
        let target = file.resolved()
        guard !target.isLink else { return false }  // a link to itself
        return ([library] + added.map(\.folder)).contains { target.relative(to: $0.resolved()) != nil }
    }
}
