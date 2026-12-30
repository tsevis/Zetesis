import Foundation

/// Keeps a folder of topics in the library, filled with links to each book's files (Engine/make_topic_folders.py).
/// Nothing is moved. Only links that should not be there are removed and only missing ones made; the folder must only
/// ever hold links, anything else stops the work.
struct TopicFolders {
    static let name = "_Topics", legacyName = "_ΘΕΜΑΤΑ"
    private static let unsortedFolder = "Unsorted"

    let home: EngineHome

    /// False when the folder is not ours to fill.
    @discardableResult
    func fill() throws -> Bool {
        let out = home.topicFolder
        guard !out.isLink else {
            complain("\(out.text) is a link, not a folder of topics: left alone.")
            return false
        }
        guard let have = out.exists ? try links(in: out) : Ordered() else {
            complain("\(out.text) holds real files, not only links: left alone.")
            return false
        }
        let want = try wanted(in: out)
        let wantedByName = Dictionary(want.pairs.map { (Self.plain($0), $1) }) { $1 }
        let stale = have.pairs.filter { wantedByName[Self.plain($0)] != $1 }.map(\.0)
        for link in stale { guard unlink(link.text) == 0 else { throw FileError(link) } }
        let kept = Set(have.keys.map(Self.plain)).subtracting(stale.map(Self.plain))
        for (link, target) in want.pairs where !kept.contains(Self.plain(link)) {
            try link.parent.makeFolder()
            // A name differing only in case or accents may be there already, on this volume.
            guard symlink(target.string, link.text) == 0 || errno == EEXIST else { throw FileError(link) }
        }
        try removeEmptyFolders(in: out)
        if !stale.isEmpty || want.count != have.count {
            complain("topic folders: \(stale.count) links removed, \(want.count - have.count + stale.count) added")
        }
        return true
    }

    /// HFS+ hands back decomposed names; paths are compared in one form.
    private static func plain(_ path: PosixPath) -> ExactText { ExactText(path.text.precomposedStringWithCanonicalMapping) }

    /// Each link that should be there, and what it leads to.
    private func wanted(in out: PosixPath) throws -> Ordered<PosixPath, ExactText> {
        guard let books = try JSONReader.read(home.inventory.contents()).array?.map(\.object) else { throw IndexedBook.NotUnderstood() }
        let topics = try Topics(home: home)
        return books.reduce(into: Ordered()) { links, book in
            let topic = book?["key"]?.string.flatMap { topics[ExactText($0)]?.topic.string } ?? ""
            let folder = out / Self.safe(topic.isEmpty ? Self.unsortedFolder : topic)
            let folderOfBook = book?["folder"]?.string.flatMap { $0.isEmpty ? nil : $0 }
            for path in (book?["files"]?.strings ?? []) + [folderOfBook].compactMap({ $0 }) {
                let link = folder / Self.safe(PosixPath(path).name), target = ExactText(home.folders.place(path).from(folder))
                if links[link] == nil { links[link, default: target] = target }
            }
        }
    }

    /// A single file name: no separators or control characters, and no leading dot ("..", hidden files).
    static func safe(_ name: String) -> String {
        let good = name.letters.compactMap { letter -> Unicode.Scalar? in
            if letter == "/" || letter == ":" { return "-" }
            return switch letter.properties.generalCategory {
            case .control, .format, .surrogate, .privateUse, .unassigned: nil
            default: letter
            }
        }
        let plain = Letters(good.stripped.drop { $0 == "." }).stripped
        return plain.isEmpty ? "untitled" : plain.string
    }

    /// Every link now in the folder and what it leads to; nil when it holds anything but links and folders.
    private func links(in folder: PosixPath) throws -> Ordered<PosixPath, ExactText>? {
        var found = Ordered<PosixPath, ExactText>()
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.text) {
            let path = folder / name
            if path.isLink {
                guard !name.hasPrefix(".") else { continue }
                let target = path.linkedTo ?? ""
                found[path, default: target] = target
            } else if path.isFolder {
                guard let inside = try links(in: path) else { return nil }
                for (link, target) in inside.pairs { found[link, default: target] = target }
            } else if !name.hasPrefix(".") {  // Finder's .DS_Store
                return nil
            }
        }
        return found
    }

    private func removeEmptyFolders(in out: PosixPath) throws {
        guard out.exists else { return }
        for name in try FileManager.default.contentsOfDirectory(atPath: out.text) {
            let folder = out / name
            if folder.isFolder, !folder.isLink { rmdir(folder.text) }  // which removes it only when it is empty
        }
    }
}
