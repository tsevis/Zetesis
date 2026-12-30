import Foundation

/// Where the copies of a book that were not kept go: the folder `_Duplicates` at the top of the folder they
/// are in, under the path they had there, so that they can come back. The engine does not read it
/// (EngineSwift/FolderWalk.swift).
enum AsideFolder {
    static let name = "_Duplicates"

    /// A file or a folder to move, as paths of the index.
    struct Move: Hashable, Codable, Sendable {
        let from: String
        let to: String
        var back: Move { Move(from: to, to: from) }
    }

    /// A copy that was moved, by its book's key, with what was moved for it.
    struct Copy: Hashable, Codable, Sendable {
        let key: String
        let moves: [Move]
    }

    /// `relative` in `_Duplicates`. A path in a folder that was added to the library begins with that folder's
    /// name (FolderNames): its copies stay in it, on its own disk. Nil for such a folder itself, and when a folder
    /// that was added is itself called `_Duplicates`: that one is the person's.
    static func path(of relative: String, folders: Set<String>) -> String? {
        let parts = relative.split(separator: "/", maxSplits: 1).map(String.init)
        guard let first = parts.first, !folders.contains(name) else { return nil }
        guard folders.contains(first) else { return "\(name)/\(relative)" }
        return parts.count == 2 ? "\(first)/\(name)/\(parts[1])" : nil
    }

    /// What goes when `book` is not kept: its files and the folder of its Markdown. Nothing, when that folder is
    /// not the book's own: the Markdown left behind without its file would be read as one more book.
    static func moves(of book: Book, among books: some Sequence<Book>, folders: Set<String>) -> [Move] {
        let own = book.folder.flatMap { isOwn($0, of: book, among: books) ? $0 : nil }
        guard own != nil || (book.folder == nil && book.markdown.isEmpty) else { return [] }
        let files = book.files.filter { file in own.map { !isInside(file, $0) } ?? true }
        return (files + (own.map { [$0] } ?? [])).compactMap { from in path(of: from, folders: folders).map { Move(from: from, to: $0) } }
    }

    /// The folder beside the book's file, named as the file is, with all the book's Markdown and nothing of
    /// another book in it. The engine takes any folder with Markdown for a book's (EngineSwift/FolderWalk.swift), also
    /// one that holds other books.
    private static func isOwn(_ folder: String, of book: Book, among books: some Sequence<Book>) -> Bool {
        guard folder == book.key, book.markdown.allSatisfy({ isInside($0, folder) }) else { return false }
        return !books.contains { other in
            other.id != book.id && (other.files + other.markdown + [other.folder].compactMap { $0 }).contains { isInside($0, folder) }
        }
    }

    /// The folders in `_Duplicates` above `path`, the deepest first and `_Duplicates` itself last: what a move
    /// out of it may have left empty. None for a path that is not in `_Duplicates`.
    static func parents(of path: String, folders: Set<String>) -> [String] {
        let parts = path.split(separator: "/").map(String.init)
        guard let place = parts.prefix(2).firstIndex(of: name), place == 0 || folders.contains(parts[0]), parts.count > place + 1 else { return [] }
        return stride(from: parts.count - 1, to: place, by: -1).map { parts[..<$0].joined(separator: "/") }
    }

    private static func isInside(_ path: String, _ folder: String) -> Bool { path == folder || path.hasPrefix(folder + "/") }
}

/// Moves copies between their places and `_Duplicates`. It writes over nothing, moves no link, and removes
/// nothing but the folders in `_Duplicates` that its own moves left empty.
struct AsideMover {
    let library: URL
    /// The folders added to the library, by their names (LibraryFolders).
    let folders: [String: String]
    private var files: FileManager { .default }
    private var names: Set<String> { Set(folders.keys) }
    /// The files that may be books, whether Zetesis reads them or not.
    private static let books = FolderSurvey.readable.union(FolderSurvey.forBiblioteca).union(FolderSurvey.unknown)

    /// The folders `_Duplicates` that are there.
    var places: [URL] {
        ([library] + folders.values.sorted().map { URL(filePath: $0, directoryHint: .isDirectory) })
            .map { $0.appending(path: AsideFolder.name, directoryHint: .isDirectory) }.filter { files.fileExists(atPath: $0.path) }
    }

    /// What to move for `book`. Nothing, when its folder holds a book that the index does not know: filed there
    /// since the library was last read, it would go with the copy.
    func plan(for book: Book, among books: some Sequence<Book>) -> [AsideFolder.Move] {
        let moves = AsideFolder.moves(of: book, among: books, folders: names)
        let known = Set(book.files)
        let holdsAStranger = moves.contains { move in
            (files.enumerator(atPath: url(move.from).path)?.compactMap { $0 as? String } ?? []).contains { inner in
                Self.books.contains((inner as NSString).pathExtension.lowercased()) && !known.contains(move.from + "/" + inner)
            }
        }
        return holdsAStranger ? [] : moves
    }

    /// Makes the copies in `_Duplicates` those of `target`, from `current`: the others come back, the new ones go.
    /// Says which are there afterwards: also one that could not come back, and not one that could not go.
    func settle(_ current: [AsideFolder.Copy], as target: [AsideFolder.Copy]) -> [AsideFolder.Copy] {
        let staying = current.filter { target.contains($0) && holds($0) }
        let waiting = current.filter { !target.contains($0) }.filter { !comesBack($0) }
        let gone = target.filter { !current.contains($0) }.filter { !moveTogether($0.moves).isEmpty }
        return staying + waiting + gone
    }

    /// The file of `book` is where the index has it, and is no link: it may be kept for the others.
    func isThere(_ book: Book) -> Bool {
        guard let file = book.mainFile ?? book.markdown.first, isInPlace(file),
              let its = try? url(file).resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]) else { return false }
        return its.isRegularFile == true && (its.fileSize ?? 0) > 0
    }

    /// `copy` is in `_Duplicates`, or its disk is away and it may be.
    func holds(_ copy: AsideFolder.Copy) -> Bool { isAway(copy) || !standing(copy).isEmpty }

    /// All of `moves` or none of them: what was moved before one failed goes back. Says what stays moved: nothing
    /// after a failure, unless something could not go back either.
    func moveTogether(_ moves: [AsideFolder.Move]) -> [AsideFolder.Move] {
        let done = moves.filter(move)
        guard done.count < moves.count else { return done }
        return done.reversed().filter { !move($0.back) }
    }

    /// What is still in `_Duplicates` of `copy`: the person may have deleted it there, or a part of it.
    private func standing(_ copy: AsideFolder.Copy) -> [AsideFolder.Move] {
        copy.moves.filter { files.fileExists(atPath: url($0.to).path) }
    }

    /// The folder of the library that `copy` is in cannot be seen: its disk is not connected, or it was taken off the list.
    private func isAway(_ copy: AsideFolder.Copy) -> Bool {
        copy.moves.contains { move in
            let first = move.to.split(separator: "/").first.map(String.init) ?? ""
            guard first != AsideFolder.name else { return !files.fileExists(atPath: library.path) }
            return folders[first].map { !files.fileExists(atPath: $0) } ?? true
        }
    }

    /// False when `copy` has to wait: its disk is away, or something stands where it was.
    private func comesBack(_ copy: AsideFolder.Copy) -> Bool {
        guard !isAway(copy) else { return false }
        let there = standing(copy)
        return moveTogether(there.map(\.back)).count == there.count
    }

    /// False when the file is not there, is a link, or something stands in its place.
    private func move(_ move: AsideFolder.Move) -> Bool {
        guard isInPlace(move.from), isInPlace(move.to) else { return false }
        let (from, to) = (url(move.from), url(move.to))
        let isLink = (try? from.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? true
        guard !isLink, files.fileExists(atPath: from.path), !files.fileExists(atPath: to.path) else { return false }
        do {
            try files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.moveItem(at: from, to: to)
        } catch {
            return false
        }
        tidy(after: move.from)
        return true
    }

    /// Removes the folders of `_Duplicates` that a move out of `path` left empty. A folder that cannot be read
    /// is not empty, and `rmdir` removes none that holds anything.
    private func tidy(after path: String) {
        for folder in AsideFolder.parents(of: path, folders: names).map(url) {
            guard let left = try? files.contentsOfDirectory(atPath: folder.path), left.allSatisfy({ $0 == ".DS_Store" }) else { return }
            try? files.removeItem(at: folder.appending(path: ".DS_Store"))
            guard rmdir(folder.path) == 0 else { return }
        }
    }

    /// False when a folder on the way to `path` is a link: what is moved there would leave the library.
    private func isInPlace(_ path: String) -> Bool {
        let parts = path.split(separator: "/").map(String.init)
        let first = names.contains(parts.first ?? "") ? 2 : 1
        return !(first..<max(first, parts.count)).contains { count in
            let folder = url(parts[..<count].joined(separator: "/")).path(percentEncoded: false)
            return (try? files.destinationOfSymbolicLink(atPath: folder)) != nil
        }
    }

    private func url(_ relative: String) -> URL { FolderNames.url(relative, in: library, folders: folders) }
}
