/// The inventory: one entry per book, linking its files and the folder of its Markdown and pictures, as scan() of
/// Engine/inventory.py makes it.
struct Inventory {
    private struct Entry {
        var files: [String] = [], markdown: [String] = [], folder: String?, extraFolders: [String] = []
    }

    /// A folder with more text files than this holds page dumps (scans' recognised text), not books.
    private static let maxTextBooks = 5
    private static let textFile = ".txt"
    /// A folder's name that is only the beginning of a title must be this long to say which.
    private static let minCutTitle = 15
    /// What a converter calls the folder of its pages for machines.
    private static let machineFolder: ExactText = "machine"

    private let walk: FolderWalk
    private var order: [ExactText] = []
    private var entries: [ExactText: Entry] = [:]

    init(_ walk: FolderWalk) {
        self.walk = walk
        attach(addFiles())
        mergeOrphans()
    }

    var json: JSONValue {
        .array(entries.keys.sorted().enumerated().map { n, key in
            let entry = entries[key] ?? Entry(), name = BookName(PosixPath(key.string).name)
            let images = entry.folder.flatMap { walk.listings[ExactText($0)]?.images } ?? 0
            return .object(JSONObject([
                ("id", .number(n)), ("key", .text(key)), ("title", .string(name.title)), ("author", .string(name.author)),
                ("files", .strings(Self.sorted(entry.files))), ("md", .strings(Self.sorted(entry.markdown))),
                ("folder", entry.folder.map { .string($0) } ?? .null), ("extra_folders", .strings(entry.extraFolders)), ("images", .number(images)),
            ]))
        })
    }

    private static func sorted(_ paths: [String]) -> [String] { paths.map { ExactText($0) }.sorted().map(\.string) }

    /// Changes the entry of a book, a new one when there is none.
    private mutating func change(_ key: ExactText, _ change: (inout Entry) -> Void) {
        if entries[key] == nil { order.append(key) }
        change(&entries[key, default: Entry()])
    }

    /// The books that are files. Returns the Markdown files, with the folder of each.
    private mutating func addFiles() -> [(folder: ExactText, path: String)] {
        var markdown: [(ExactText, String)] = []
        for folder in walk.order {
            guard let files = walk.listings[folder]?.files else { continue }
            let hasTextBooks = holdsTextBooks(folder, files), path = PosixPath(folder.string)
            for name in Self.sorted(files) {
                let (stem, ending) = PosixPath.split(name), kind = ending.pythonLowercased
                let file = folder == "" ? name : folder.string + "/" + name
                if FolderWalk.bookKinds.contains(kind), kind != Self.textFile || (hasTextBooks && !Self.isNotABook(stem)) {
                    change(ExactText((path / stem).text)) { $0.files.append(file) }
                } else if kind == FolderWalk.markdown, !walk.isTop(folder), !path.parts.contains(Self.machineFolder), name.pythonLowercased != "readme.md" {
                    markdown.append((folder, file))
                }
            }
        }
        return markdown
    }

    /// Text files are books at the top of the library's folders, and in folders that hold a few of them and no Markdown.
    private func holdsTextBooks(_ folder: ExactText, _ files: [String]) -> Bool {
        if walk.isTop(folder) { return true }
        let kinds = files.map { PosixPath.split($0).ending.pythonLowercased }
        return !kinds.contains(FolderWalk.markdown) && kinds.filter { $0 == Self.textFile }.count <= Self.maxTextBooks
    }

    /// Text files that come with downloads.
    private static func isNotABook(_ stem: String) -> Bool {
        let name = stem.ends(with: "\n") ? String(stem.dropLast()).caseless : stem.caseless
        return ["manifest", "readme", "licence", "license", "copying", "changelog", "checksum", "checksums"].contains { name.ends(with: $0) }
    }

    /// Gives every Markdown file to the book whose folder it is in, or makes a book of its folder.
    private mutating func attach(_ markdown: [(folder: ExactText, path: String)]) {
        let beside = Dictionary(grouping: order) { ExactText(PosixPath($0.string).parent.text) }
        let shelves = beside.mapValues { BookNames($0) }
        for (folder, path) in markdown {
            change(Self.owner(of: PosixPath(folder.string), shelves) ?? folder) { book in
                book.markdown.append(path)
                if book.folder.map({ folder.string.codePoints < $0.codePoints }) ?? true { book.folder = folder.string }
            }
        }
    }

    /// The book a folder of Markdown belongs to, by its own name or that of a folder around it, the deepest first.
    private static func owner(of folder: PosixPath, _ shelves: [ExactText: BookNames]) -> ExactText? {
        var folder = folder
        while !folder.parts.isEmpty {
            if let found = shelves[ExactText(folder.parent.text)]?.book(of: folder.name) { return found }
            folder = folder.parent
        }
        return nil
    }

    /// Attaches the folders that no file stands beside to a book file of the same title anywhere in the library.
    private mutating func mergeOrphans() {
        let withFiles = BookNames(order.filter { entries[$0]?.files.isEmpty == false })
        for key in order {
            guard let orphan = entries[key], orphan.files.isEmpty else { continue }
            let name = Self.withoutConverterMark(PosixPath(key.string).name), plain = BookName.plain(name)
            guard let owner = withFiles.book(of: name) ?? (plain.codePoints >= Self.minCutTitle ? withFiles.book(beginning: plain) : nil) else { continue }
            change(owner) { book in
                book.markdown += orphan.markdown
                book.folder = book.folder ?? orphan.folder
                if let folder = orphan.folder { book.extraFolders.append(folder) }
            }
            entries[key] = nil
        }
    }

    /// Without the "-0123456789ab-verified" that a converter adds.
    private static func withoutConverterMark(_ name: String) -> String {
        let hexadecimal = Set("0123456789abcdef".utf8), bytes = Array(name.utf8)
        for ending in ["-verified", "-balanced"] where name.ends(with: ending) {
            let mark = bytes.dropLast(ending.utf8.count).suffix(13)
            if mark.count == 13, mark.first == UInt8(ascii: "-"), mark.dropFirst().allSatisfy(hexadecimal.contains) {
                return String(decoding: bytes.dropLast(ending.utf8.count + 13), as: UTF8.self)
            }
        }
        return name
    }
}
