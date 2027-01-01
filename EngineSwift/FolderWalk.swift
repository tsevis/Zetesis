import Foundation

/// The library, or most of it, is not where it was: most likely a disk that is not mounted.
struct LibraryUnreachable: LocalizedError {
    let errorDescription: String?
}

/// What a folder holds: its folders, its book and Markdown files, and how many pictures.
struct FolderListing {
    /// Of a listing that is to be made again whatever the folder says.
    static let noTime: Int64 = -1

    let folders: [String], files: [String], images: Int, modified: Int64

    func at(_ time: Int64) -> FolderListing { FolderListing(folders: folders, files: files, images: images, modified: time) }

    var json: JSONValue {
        .object(JSONObject([("d", .strings(folders)), ("f", .strings(files)), ("i", .number(images)), ("m", .number(modified))]))
    }

    init(folders: [String], files: [String], images: Int, modified: Int64) {
        (self.folders, self.files, self.images, self.modified) = (folders, files, images, modified)
    }

    init?(_ json: JSONValue?) {
        guard let kept = json?.object, let folders = kept["d"]?.strings, let files = kept["f"]?.strings,
              let images = kept["i"]?.integer, let modified = kept["m"]?.integer else { return nil }
        self.init(folders: folders, files: files, images: Int(images), modified: modified)
    }
}

extension FolderListing {
    /// The folders of an inventory with the books in them, for when the listings themselves are lost; none when it is
    /// lost too. Each is to be listed again as soon as that can be done.
    static func remembered(from inventory: PosixPath) -> [ExactText: FolderListing] {
        let books = (try? JSONReader.read(inventory.contents()).array)?.compactMap(\.object) ?? []
        var folders: [ExactText: Set<ExactText>] = [:], files: [ExactText: Set<ExactText>] = [:], images: [ExactText: Int] = [:]
        for book in books {
            if let folder = book["folder"]?.string, let count = book["images"]?.integer { images[ExactText(folder)] = Int(count) }
            for path in (book["files"]?.strings ?? []) + (book["md"]?.strings ?? []) {
                var path = PosixPath(path)
                files[ExactText(path.parent.text), default: []].insert(ExactText(path.name))
                while path.parent.parts.count > 0 {
                    path = path.parent
                    folders[ExactText(path.parent.text), default: []].insert(ExactText(path.name))
                }
            }
        }
        return Dictionary(uniqueKeysWithValues: Set(folders.keys).union(files.keys).map { folder in
            (folder, FolderListing(folders: (folders[folder] ?? []).sorted().map(\.string), files: (files[folder] ?? []).sorted().map(\.string),
                                   images: images[folder] ?? 0, modified: noTime))
        })
    }
}

/// Every folder of the library, by its path in the inventory, in the order they are visited (walk in
/// Engine/inventory.py). A folder is listed again only when its modification time changed, which happens whenever an
/// entry in it is added, removed or renamed; so a large library costs a look at every folder, not at every file.
struct FolderWalk {
    static let bookKinds: Set<String> = [".pdf", ".epub", ".djvu", ".txt", ".docx", ".doc", ".rtf", ".odt"]
    static let markdown = ".md"
    private static let imageKinds: Set<String> = [".jpg", ".jpeg", ".png", ".gif", ".webp"]
    /// Folders of the engine and of the app inside a library, which are not the library's.
    static let skipped: Set<String> = ["_SEARCH", TopicFolders.legacyName, TopicFolders.name, "_Duplicates"]
    static let converterEnding = "_jp2"
    /// A folder changed so recently is kept without its time: HFS+ keeps whole seconds, so a file added later in the
    /// same second would leave the time as it is.
    private static let fresh: Int64 = 3_000_000_000

    private let places: LibraryPlaces, lastInventory: PosixPath
    /// What the books of the last inventory say the folders held, asked for only when the listings do not.
    private lazy var remembered = FolderListing.remembered(from: lastInventory)
    private(set) var order: [ExactText] = []
    private(set) var listings: [ExactText: FolderListing] = [:]
    /// The folders that could not be read, whose books stay as they were.
    private(set) var closed: Set<ExactText> = []

    init(home: EngineHome) throws {
        (places, lastInventory) = (home.folders, home.inventory)
        let kept = (try? JSONReader.read(home.folderListings.contents()).object) ?? JSONObject()
        var stack = places.names + [""]
        while let folder = stack.popLast() {
            guard let listing = try visit(folder, kept: FolderListing(kept[ExactText(folder)])) else { continue }
            order.append(ExactText(folder))
            listings[ExactText(folder)] = listing
            // Reverse-sorted onto the stack, so folders are visited in sorted order, each before what is in it.
            let inside = listing.folders.map { ExactText($0) }.sorted(by: >).filter {
                !Self.skipped.contains($0.string) && !$0.string.ends(with: Self.converterEnding) && !(folder.isEmpty && places.isAdded($0))
            }
            stack.append(contentsOf: inside.map { folder.isEmpty ? $0.string : folder + "/" + $0.string })
        }
    }

    /// The library's folder itself, or one added to it.
    func isTop(_ folder: ExactText) -> Bool { folder == "" || places.isAdded(folder) }

    private mutating func visit(_ folder: String, kept: FolderListing?) throws -> FolderListing? {
        let path = folder.isEmpty ? places.library : places.place(folder)
        do {
            guard let modified = path.modified else { throw FileError(path) }
            if let kept, kept.modified == modified { return kept }
            return try list(path).at(modified)
        } catch let error as FileError {
            guard !folder.isEmpty, places.library.isFolder else {
                throw LibraryUnreachable(errorDescription: "the library cannot be read: \(error.localizedDescription)")
            }
            let isAway = places.isAway(folder), isDeleted = [ENOENT, ENOTDIR].contains(error.code) && !isAway
            if !isDeleted && !isAway { closed.insert(ExactText(folder)) }
            // A folder that is there but cannot be read, or whose disk is away, keeps the books it had.
            return isDeleted ? nil : kept ?? remembered[ExactText(folder)]
        }
    }

    private func list(_ path: PosixPath) throws -> FolderListing {
        guard let open = opendir(path.text) else { throw FileError(path) }
        defer { closedir(open) }
        var folders: [String] = [], files: [String] = [], images = 0
        errno = 0
        while let entry = readdir(open) {
            defer { errno = 0 }
            let length = Int(entry.pointee.d_namlen)
            // A name that is not UTF-8 could not be written in the inventory; macOS's own disks have none.
            guard let name = withUnsafeBytes(of: entry.pointee.d_name, { String(validating: $0.prefix(length), as: UTF8.self) }),
                  !name.begins(with: ".") else { continue }
            let file = path / name, kind = PosixPath.split(name).ending.pythonLowercased
            if isFolder(file, type: Int32(entry.pointee.d_type)) {
                folders.append(name)
            } else if (Self.bookKinds.contains(kind) || kind == Self.markdown) && !isDevice(file, type: Int32(entry.pointee.d_type)) && places.holds(file) {
                files.append(name)
            } else if Self.imageKinds.contains(kind) {
                images += 1
            }
        }
        guard errno == 0 else { throw FileError(path) }
        return FolderListing(folders: folders, files: files, images: images, modified: FolderListing.noTime)
    }

    /// A link to a folder is not one.
    private func isFolder(_ file: PosixPath, type: Int32) -> Bool {
        type == DT_DIR || (type == DT_UNKNOWN && file.isFolder && !file.isLink)
    }

    /// A pipe, a socket or a device, or a link to one: whoever opens it may wait for ever.
    private func isDevice(_ file: PosixPath, type: Int32) -> Bool {
        switch type {
        case DT_FIFO, DT_SOCK, DT_CHR, DT_BLK: true
        case DT_LNK, DT_UNKNOWN: file.exists && !file.isFile && !file.isFolder
        default: false
        }
    }

    func save(to path: PosixPath) throws {
        let recent = Int64(Date().timeIntervalSince1970 * 1e9) - Self.fresh
        let kept = order.compactMap { folder in
            listings[folder].map { (folder, ($0.modified < recent ? $0 : $0.at(FolderListing.noTime)).json) }
        }
        try SafeWrite.write(JSONWriter.write(.object(JSONObject(kept))), to: path)
    }
}
