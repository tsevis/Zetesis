import Foundation

/// What is in the folders and files a person points at on the Mac: books the library has, and files it does not have yet.
struct PickedPlaces: Equatable, Sendable {
    /// Books of the library that are there, each once.
    private(set) var books: [Int64] = []
    /// Files of books that are in no folder of the library.
    private(set) var strangers: [URL] = []
    /// Of both, those that were pointed at themselves and not through a folder.
    private(set) var pointedBooks: Set<Int64> = []
    private(set) var pointedFiles: Set<URL> = []
    /// There were more files than are looked through.
    private(set) var isCut = false

    /// The files of books the engine reads (FolderWalk.bookKinds), but for the plain text, which a folder of anything has.
    private static let kinds: Set<String> = ["pdf", "epub", "djvu", "docx", "doc", "rtf", "odt"]
    private static let pointedKinds = kinds.union(["txt"])

    /// Where the library is asked first, as the index knows it: a folder of its own is not read from the disk.
    /// - Parameters:
    ///   - mostFiles: of those the library does not have.
    ///   - mostSeen: files and folders of any kind: a whole disk may be pointed at.
    static func look(at picked: [URL], for books: [Book], library: URL, folders: [String: String],
                     mostFiles: Int = 400, mostSeen: Int = 60_000) -> PickedPlaces {
        let roots = Roots(library: library, folders: folders), shelf = FilePlaces(books)
        var found = PickedPlaces(), seen = 0
        for url in picked {
            if Task.isCancelled { break }
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true {
                found.add(url, roots, shelf, kinds: pointedKinds, isPointed: true)
                continue
            }
            let known = roots.path(of: url).map(shelf.books(under:)) ?? []
            found.add(known)
            if known.isEmpty { found.walk(url, roots, shelf, mostFiles: mostFiles, mostSeen: mostSeen, seen: &seen) }
        }
        return found
    }

    private mutating func walk(_ folder: URL, _ roots: Roots, _ shelf: FilePlaces, mostFiles: Int, mostSeen: Int, seen: inout Int) {
        let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        while let file = walk?.nextObject() as? URL {
            seen += 1
            guard seen <= mostSeen, strangers.count < mostFiles else {
                isCut = true
                return
            }
            if Task.isCancelled { return }
            if (try? file.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                // A folder of the library inside this one is known already.
                if let path = roots.path(of: file) {
                    add(shelf.books(under: path))
                    walk?.skipDescendants()
                }
            } else {
                add(file, roots, shelf, kinds: Self.kinds, isPointed: false)
            }
        }
    }

    private mutating func add(_ found: [Int64]) {
        let known = Set(books)
        books += found.filter { !known.contains($0) }
    }

    /// A link counts as what it leads to.
    private mutating func add(_ file: URL, _ roots: Roots, _ shelf: FilePlaces, kinds: Set<String>, isPointed: Bool) {
        let real = file.standardizedFileURL.resolvingSymlinksInPath()
        if let path = roots.path(of: real) {
            guard let book = shelf.book(at: path) else { return }
            add([book])
            if isPointed { pointedBooks.insert(book) }
        } else if kinds.contains(real.pathExtension.lowercased()), (try? real.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
            if !strangers.contains(real) { strangers.append(real) }
            if isPointed { pointedFiles.insert(real) }
        }
    }
}

/// The folders of a library, and how the index writes the paths in them (FolderNames).
private struct Roots {
    private let added: [(name: String, parts: [String])]
    private let library: [String]

    init(library: URL, folders: [String: String]) {
        self.library = FolderNames.parts(library)
        added = folders.map { ($0.key, FolderNames.parts(URL(filePath: $0.value, directoryHint: .isDirectory))) }
    }

    /// The path of a file or a folder of the library as its index has it, empty for the library itself; nil for what is elsewhere.
    func path(of url: URL) -> String? {
        let parts = FolderNames.parts(url)
        if let root = added.first(where: { parts.starts(with: $0.parts) }) {
            return ([root.name] + parts.dropFirst(root.parts.count)).joined(separator: "/")
        }
        return parts.starts(with: library) ? parts.dropFirst(library.count).joined(separator: "/") : nil
    }
}

/// The books by the places of their files.
private struct FilePlaces {
    private let places: [(path: String, book: Int64)]
    private let byPath: [String: Int64]

    init(_ books: [Book]) {
        places = books.flatMap { book in (book.files + book.markdown).map { ($0, book.id) } }
        byPath = Dictionary(places.map { ($0.path, $0.book) }) { first, _ in first }
    }

    func book(at path: String) -> Int64? { byPath[path] }

    func books(under folder: String) -> [Int64] {
        let start = folder.isEmpty ? "" : folder + "/"
        var seen: Set<Int64> = []
        return places.filter { $0.path.hasPrefix(start) && seen.insert($0.book).inserted }.map(\.book)
    }
}
