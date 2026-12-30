import Foundation

/// When the library last changed (last_change, wait_until_quiet and moved_on of Engine/update.py).
struct LibraryChanges {
    private static let ignored = FolderWalk.skipped.union([".DS_Store"])
    private static let recent = 24.0 * 3600
    private static let pollEvery = 15.0, maxWait = 3.0 * 3600

    let home: EngineHome

    /// The newest change anywhere in the library: every folder's times, and the files of folders that changed within a
    /// day (a file being copied into an existing folder changes only itself).
    func last() -> Double {
        let since = secondsNow() - Self.recent
        var newest = 0.0, stack = [home.library.text] + home.folders.all.map(\.text)
        while let path = stack.popLast() {
            var folder = stat()
            guard stat(path, &folder) == 0, let open = opendir(path) else { continue }
            defer { closedir(open) }
            newest = max(newest, Self.past(folder))
            let looksAtFiles = max(folder.st_mtimespec.seconds, folder.st_ctimespec.seconds) >= since
            while let entry = readdir(open) {
                let name = withUnsafeBytes(of: entry.pointee.d_name) { String(decoding: $0.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self) }
                if name.begins(with: ".") || name.ends(with: FolderWalk.converterEnding) || Self.ignored.contains(name) { continue }
                let type = Int32(entry.pointee.d_type), here = path + "/" + name
                if type == DT_DIR {
                    stack.append(here)
                } else if looksAtFiles || type == DT_UNKNOWN {
                    var file = stat()
                    guard lstat(here, &file) == 0 else { continue }
                    if file.st_mode & S_IFMT == S_IFDIR { stack.append(here) } else if looksAtFiles { newest = max(newest, Self.past(file)) }
                }
            }
        }
        return newest
    }

    /// The newest of its times that have come; 0 when none has. A time still to come (a camera's clock, an old archive)
    /// says nothing. The clock is read after the file was: one written since the search began has changed too.
    private static func past(_ file: stat) -> Double {
        let now = secondsNow()
        return [file.st_mtimespec.seconds, file.st_ctimespec.seconds].filter { $0 <= now }.max() ?? 0
    }

    /// The library changed after this, or is not there any more: long work on it stops.
    func movedOn(since: Double) -> Bool { !home.library.isFolder || last() >= since }

    /// Waits until nothing has changed for so long, so that a copy in progress is not indexed half-way. False when that
    /// did not come in hours.
    func waitUntilQuiet(_ settle: Double, _ journal: Journal) -> Bool {
        let start = secondsNow()
        while secondsNow() - start < Self.maxWait {
            let idle = secondsNow() - last()
            if idle >= settle { return true }
            say("@phase waiting")
            journal.note("the folder is still changing, waiting (\(Int(settle - idle))s)")
            usleep(UInt32(min(Self.pollEvery, settle - idle + 1) * 1e6))
        }
        journal.note("the folder did not settle within \(Int(Self.maxWait) / 3600) hours, stopping")
        return false
    }
}

private extension timespec {
    var seconds: Double { Double(tv_sec) + 1e-9 * Double(tv_nsec) }
}
