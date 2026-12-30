import Foundation

/// Keeps one copy of the index that was looked through and found sound, for the day the index is damaged: to describe
/// every page again would take hours. On an APFS disk the copy takes room only for what changed since.
struct IndexCare {
    enum Finding { case sound, damaged, none }

    private static let days = 7.0

    let home: EngineHome
    private var folder: PosixPath { home.safetyFolder }
    private var kept: PosixPath { folder / "index.db" }

    /// The copy is missing or a week old.
    var isDue: Bool { kept.modified.map { secondsNow() - Double($0) / 1e9 > Self.days * 86400 } ?? true }

    /// Looks the whole index through, half a minute for one of 2,5 GB, and keeps it if it is sound. A copy of it is
    /// looked through, so nobody waits for the index meanwhile.
    func examine() throws -> Finding {
        guard let index = try IndexFile.current(home: home) else { return .none }
        let copy = folder / "index.new.db"
        defer { Self.remove(copy) }
        do {
            try clone(index, to: copy)
            guard try Self.isSound(copy) else { return .damaged }
        } catch let error as DatabaseError where error.isDamaged {
            return .damaged
        }
        try takePlace(copy)
        return .sound
    }

    private static func isSound(_ copy: PosixPath) throws -> Bool {
        let db = try Database(copy)
        // Alone on it, so that nothing is left in files beside it.
        try db.run("PRAGMA journal_mode=DELETE")
        return try db.run("PRAGMA quick_check(1)").first?.first?.string == "ok" && db.run("PRAGMA user_version").first?.first?.integer != 0
    }

    /// Before the index is made anew in another form: the last one of the old form stays until the new one is found
    /// sound. A damaged one does not take the place of a copy that is.
    func keepBeforeChange(_ index: PosixPath) throws {
        let copy = folder / "index.new.db"
        defer { Self.remove(copy) }
        do {
            try clone(index, to: copy)
            guard try Self.isSound(copy) else { return }
        } catch let error as DatabaseError where error.isDamaged {
            return
        }
        try takePlace(copy)
    }

    /// Puts the kept copy in the place of a damaged index. False when there is none.
    func mend() throws -> Bool {
        guard try !kept.isMissing(), try IndexFile.version(of: kept) > 0 else { return false }
        let path = IndexFile.new(home: home)
        Self.remove(path)
        try Self.copy(kept, to: path)
        try IndexFile.point(to: path, home: home)
        return true
    }

    // MARK: Files

    private func clone(_ index: PosixPath, to copy: PosixPath) throws {
        for made in [folder.parent, folder] { try made.makeOwnFolder() }
        guard chmod(folder.text, 0o700) == 0 else { throw FileError(folder) }
        Self.remove(copy)
        let db = try Database(index)
        IndexBuild.finish(db)
        // Nobody writes while the file is copied; what a reader kept from being given back to it goes with it.
        try db.transaction {
            try Self.copy(index, to: copy)
            let log = PosixPath(index.text + "-wal")
            if log.size ?? 0 > 0 { try Self.copy(log, to: PosixPath(copy.text + "-wal")) }
        }
    }

    private func takePlace(_ copy: PosixPath) throws {
        // A write-ahead log that came with it is given back first.
        try Database(copy).run("PRAGMA journal_mode=DELETE")
        guard rename(copy.text, kept.text) == 0 else { throw FileError(kept) }
        utimes(kept.text, nil)  // a clone has the times of the file it was made from
    }

    /// Only as a clone: another 2,5 GB could fill the disk.
    private static func copy(_ from: PosixPath, to: PosixPath) throws {
        guard clonefile(from.text, to.text, 0) == 0 else { throw FileError(to) }
    }

    private static func remove(_ path: PosixPath) { for ending in ["", "-wal", "-shm", "-journal"] { unlink(path.text + ending) } }
}
