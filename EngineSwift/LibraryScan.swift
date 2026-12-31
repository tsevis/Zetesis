import Foundation

/// Looks through the library's folders and writes the inventory (refresh_inventory in Engine/update.py).
enum LibraryScan {
    private static let maxLossShare = 0.5
    /// A small library may lose a handful of books without being suspected.
    private static let maxLossUnchecked = 20

    /// True when the set of books or their files changed. A library that suddenly looks empty or lost most of its books
    /// is taken at its word only by a full rebuild, which the person asks for after clearing books out; otherwise it is
    /// most likely a disk that is not mounted.
    static func refresh(home: EngineHome, full: Bool) throws -> Bool {
        let old = try lastInventory(home: home)
        let walk = try FolderWalk(home: home)
        for folder in walk.closed { complain("a folder cannot be read, its books stay as they were: \(folder.string)") }
        let new = Inventory(walk).json
        try home.dataFolder.makeOwnFolder()
        try walk.save(to: home.folderListings)
        let found = new.array ?? [], expected = try expectedBooks(old, home: home), lost = expected.count - found.count
        let isSuspect = found.isEmpty || (lost > maxLossUnchecked && Double(lost) > Double(expected.count) * maxLossShare)
        if !expected.isEmpty, !full, isSuspect {
            throw LibraryUnreachable(errorDescription: "\(found.count) books found where there were \(old.count); the index is left as it was")
        }
        try SafeWrite.write(JSONWriter.write(new, indent: 1), to: home.inventory)
        if try !home.folders.names.isEmpty || !home.addedFolderNames.isMissing() {
            let names = home.folders.names.map { ExactText($0) }.sorted().map(\.string)
            try SafeWrite.write(JSONWriter.write(.strings(names)), to: home.addedFolderNames)
        }
        return old.map(withoutID) != found.map(withoutID)
    }

    /// The books that the library had. Where the list of them is damaged, those of the index, by their keys, or as many
    /// as there are texts: with nothing to compare, a disk that is not connected would pass for a library that was emptied.
    private static func lastInventory(home: EngineHome) throws -> [JSONValue] {
        guard try !home.inventory.isMissing() else { return [] }
        do {
            if let books = try JSONReader.read(home.inventory.contents()).array { return books }
        } catch is JSONReader.Malformed {}
        complain("the list of the books is damaged and is made anew")
        let keys = try IndexFile.current(home: home).map { try IndexFile.ids(in: $0).keys.map(\.string) } ?? []
        if !keys.isEmpty { return keys.map { .object(JSONObject([("key", .string($0))])) } }
        guard try !home.textFolder.isMissing() else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: home.textFolder.text).filter { $0.ends(with: ".jsonl") }.map { _ in .object(JSONObject()) }
    }

    /// The folders that were added to the library; none when the list of them is damaged, which is then written anew.
    private static func lastFolders(home: EngineHome) throws -> [String] {
        guard try !home.addedFolderNames.isMissing() else { return [] }
        do {
            return try JSONReader.read(home.addedFolderNames.contents()).strings ?? []
        } catch let error as JSONReader.Malformed {
            complain("the list of the folders is made anew: \(error.localizedDescription)")
            return []
        }
    }

    /// The books that should be there still: those of a folder the person took out of the library are not lost.
    private static func expectedBooks(_ old: [JSONValue], home: EngineHome) throws -> [JSONValue] {
        let before = try lastFolders(home: home)
        let takenOut = Set(before.map { ExactText($0) }).subtracting(home.folders.names.map { ExactText($0) })
        return old.filter { book in
            guard let first = (book.object?["key"]?.string).flatMap({ PosixPath($0).parts.first }) else { return true }
            return !takenOut.contains(first)
        }
    }

    private static func withoutID(_ book: JSONValue) -> JSONValue {
        guard var object = book.object else { return book }
        object["id"] = nil
        return .object(object)
    }
}

/// A line for the log of what went wrong, which the app and the person can read.
func complain(_ text: String) { FileHandle.standardError.write(Data("zetesis-engine: \(text)\n".utf8)) }
