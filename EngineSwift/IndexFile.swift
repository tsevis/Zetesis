import Foundation

/// Which file is the library's index, and which was (config.py and build_index.py).
enum IndexFile {
    /// The name in the pointer; nil when there is no pointer, or it is damaged or another library's.
    static func pointed(home: EngineHome) -> String? {
        guard let note = (try? JSONReader.read(home.pointer.contents()))?.object, note["library"]?.string == home.library.text else { return nil }
        return note["db"]?.string
    }

    /// The index in use; nil when there is none.
    static func current(home: EngineHome) throws -> PosixPath? {
        if let fixed = home.fixedIndex { return try fixed.isMissing() ? nil : fixed }
        if let named = (try? JSONReader.read(home.pointer.contents()).object)?["db"]?.string {
            let path = home.supportFolder / named
            return try path.isMissing() ? nil : path
        }
        if try home.supportFolder.isMissing() { return nil }
        // A lost pointer must not cost a rebuild from scratch: the newest finished index file is the one in use (a
        // rebuild stopped half-way leaves a newer file whose version is still 0).
        return try all(home: home).filter { $0.ends(with: ".db") }.map { ExactText($0) }.sorted(by: >)
            .map { home.supportFolder / $0.string }.first { try version(of: $0) > 0 }
    }

    /// Every file of this library's indexes, by name.
    private static func all(home: EngineHome) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: home.supportFolder.text).filter { $0.begins(with: "\(home.libraryID)-") && $0.contains(".db") }
    }

    /// 0 when it is damaged; it is then built anew. An index that only cannot be opened now is an error: taken for
    /// damaged, hours of page vectors would go with it.
    static func version(of path: PosixPath) throws -> Int64 {
        do {
            return try Database(path).run("PRAGMA user_version").first?.first?.integer ?? 0
        } catch let error as DatabaseError where error.isDamaged {
            return 0
        }
    }

    /// The id each book has in an earlier index, of any version that has them, and when it was added.
    static func ids(in path: PosixPath) throws -> IndexBuild.Kept {
        do {
            let rows = try Database(path).run("SELECT key, id, added FROM books")
            return Dictionary(uniqueKeysWithValues: rows.compactMap { row in
                guard let key = row[0].string, let id = row[1].integer else { return nil }
                return (ExactText(key), (id, row[2]))
            })
        } catch let error as DatabaseError where error.isDamaged || error.isUnknownName {
            return [:]
        }
    }

    static func new(home: EngineHome) -> PosixPath {
        // Built beside the fixed path, then moved over it: the old file is where vectors are copied from.
        if let fixed = home.fixedIndex { return PosixPath(fixed.text + ".new") }
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "yyyyMMdd-HHmmss"
        // Another one made in this second is the index in use: it is not to be written over.
        let names = (0...).lazy.map { home.supportFolder / "\(home.libraryID)-\(clock.string(from: Date() + Double($0))).db" }
        return names.first { !$0.exists }!
    }

    /// Makes it the index in use and deletes older ones; open readers keep their file until they close.
    static func point(to path: PosixPath, home: EngineHome) throws {
        if let fixed = home.fixedIndex {
            guard path != fixed else { return }
            for stale in ["-wal", "-shm"] { unlink(fixed.text + stale) }
            guard rename(path.text, fixed.text) == 0 else { throw FileError(fixed) }
            return
        }
        let note = JSONObject([("db", .string(path.name)), ("library", .string(home.library.text))])
        try SafeWrite.write(JSONWriter.write(.object(note)), to: home.pointer)
        for old in try all(home: home) where !old.begins(with: path.name) { unlink((home.supportFolder / old).text) }
    }
}
