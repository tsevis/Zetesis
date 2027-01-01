import Foundation

struct FileError: LocalizedError {
    let path: PosixPath, code: Int32
    init(_ path: PosixPath, code: Int32 = errno) { self.path = path; self.code = code }
    var errorDescription: String? { "\(path.text): \(String(cString: strerror(code)))" }
}

/// Writing the engine's working files so that a link left in their folder is never written through. The folder may
/// be one that an earlier version kept inside the library, on a disk other people write to (Engine/safewrite.py).
enum SafeWrite {
    private static let ownerOnly: mode_t = 0o600

    /// Puts data in path in one step: a reader sees the old file or the new one, never half of it. Whatever waited
    /// under the temporary name (a link, a file left by a crash) is removed first, never opened.
    static func write(_ data: Data, to path: PosixPath) throws {
        let beside = PosixPath(path.text + ".tmp")
        guard unlink(beside.text) == 0 || errno == ENOENT else { throw FileError(beside) }
        let file = open(beside.text, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, ownerOnly)
        guard file >= 0 else { throw FileError(beside) }
        do {
            defer { close(file) }
            try put(data, in: file, of: beside)
            // On the disk before anything that follows, or a power cut could leave an empty file under the new
            // name. fsync, for a disk that does not know the barrier, does not alone promise that order.
            guard fcntl(file, F_BARRIERFSYNC) == 0 || fsync(file) == 0 else { throw FileError(beside) }
        }
        guard rename(beside.text, path.text) == 0 else { throw FileError(path) }
    }

    /// Adds text to a file. An error when a link stands under its name.
    static func append(_ text: String, to path: PosixPath) throws {
        let file = open(path.text, O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW | O_CLOEXEC, ownerOnly)
        guard file >= 0 else { throw FileError(path) }
        defer { close(file) }
        try put(Data(text.utf8), in: file, of: path)
    }

    private static func put(_ data: Data, in file: Int32, of path: PosixPath) throws {
        try data.withUnsafeBytes { bytes in
            var done = 0
            while done < bytes.count {
                let count = Darwin.write(file, bytes.baseAddress! + done, bytes.count - done)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw FileError(path) }
                done += count
            }
        }
    }
}

struct NotOurs: LocalizedError {
    let path: PosixPath
    var errorDescription: String? { "\(path.text) is a link: the engine writes only into folders of its own" }
}

extension PosixPath {
    /// Opens a file, and nothing else that may have its name: a pipe would be waited for until somebody writes to it.
    func openToRead() throws -> Int32 {
        let file = open(text, O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        guard file >= 0 else { throw FileError(self) }
        var about = stat()
        guard fstat(file, &about) == 0, about.st_mode & S_IFMT == S_IFREG else {
            close(file)
            throw FileError(self, code: EFTYPE)
        }
        _ = fcntl(file, F_SETFL, 0)  // only the opening must not wait: a slow disk is waited for
        return file
    }

    func contents() throws -> Data {
        let handle = FileHandle(fileDescriptor: try openToRead(), closeOnDealloc: true)
        return try handle.readToEnd() ?? Data()
    }

    /// The first bytes of the file, limit of them at most.
    func contents(upTo limit: Int) throws -> Data {
        try FileHandle(fileDescriptor: openToRead(), closeOnDealloc: true).read(upToCount: limit) ?? Data()
    }

    /// A folder of the engine's own, made when missing. An error when a link stands in its place.
    func makeOwnFolder() throws {
        try makeFolder()
        guard !isLink else { throw NotOurs(path: self) }
    }

    func makeFolder() throws {
        try FileManager.default.createDirectory(atPath: text, withIntermediateDirectories: true)
    }
}

/// A lock that both engines hold on the same file, let go when this one ends, however it ends.
enum FileLock {
    /// Does the work only when nobody else holds the lock. False when somebody does.
    static func unlessHeld(_ path: PosixPath, _ work: () throws -> Void) throws -> Bool {
        let file = open(path.text, O_WRONLY | O_CREAT | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw FileError(path) }
        defer { close(file) }
        guard flock(file, LOCK_EX | LOCK_NB) == 0 else {
            if errno == EWOULDBLOCK { return false }
            throw FileError(path)
        }
        try work()
        return true
    }

    static func holding<Result>(_ path: PosixPath, _ work: () throws -> Result) throws -> Result {
        let file = open(path.text, O_WRONLY | O_CREAT | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw FileError(path) }
        defer { close(file) }
        while flock(file, LOCK_EX) != 0 {
            guard errno == EINTR else { throw FileError(path) }
        }
        return try work()
    }
}
