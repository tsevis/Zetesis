import Foundation

/// What the Mac may be asked to open of a library. A library can come from somebody else: a program in it
/// that goes by a book's name must be shown in the Finder, never started.
enum BookOpening {
    private static let books = FolderSurvey.readable.union(["txt", "md"])

    /// A file that is a book by its name, and by the name of what it leads to when it is a link.
    static func canOpen(file: URL) -> Bool {
        let real = file.resolvingSymlinksInPath()
        return [file, real].allSatisfy { books.contains($0.pathExtension.lowercased()) } && !isFolder(real)
    }

    /// A plain folder, not one that the Mac takes for a program or a document.
    static func canOpen(folder: URL) -> Bool {
        isFolder(folder) && (try? folder.resourceValues(forKeys: [.isPackageKey]).isPackage) == false
    }

    private static func isFolder(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false }
}
