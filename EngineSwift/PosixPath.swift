import Foundation

/// A path as its bytes are, part by part. URL and NSString rewrite accents on the way to the disk, and the
/// library's id and the books' keys are made of the bytes.
struct PosixPath: Hashable, Sendable {
    let isAbsolute: Bool
    let parts: [ExactText]

    static let root = PosixPath(isAbsolute: true, parts: [])

    init(isAbsolute: Bool, parts: [ExactText]) {
        self.isAbsolute = isAbsolute
        self.parts = parts
    }

    init(_ text: String) {
        isAbsolute = text.utf8.first == UInt8(ascii: "/")
        parts = text.utf8.split(separator: UInt8(ascii: "/")).map { ExactText(String(decoding: $0, as: UTF8.self)) }
            .filter { $0 != "." }
    }

    var text: String {
        let joined = parts.map(\.string).joined(separator: "/")
        return isAbsolute ? "/" + joined : joined.isEmpty ? "." : joined
    }

    var name: String { parts.last?.string ?? "" }

    /// The name without its last extension, and that extension with its dot, as Python's os.path.splitext.
    static func split(_ name: String) -> (stem: String, ending: String) {
        let bytes = name.utf8, dot = UInt8(ascii: ".")
        guard let last = bytes.lastIndex(of: dot), bytes[..<last].contains(where: { $0 != dot }) else { return (name, "") }
        return (String(name[..<last]), String(name[last...]))
    }

    /// The ending in small letters: what kind of file it is.
    var kind: String { Self.split(name).ending.pythonLowercased }

    var parent: PosixPath { PosixPath(isAbsolute: isAbsolute, parts: parts.dropLast()) }

    /// An absolute path takes the place of what it is added to, as in Python's pathlib.
    static func / (folder: PosixPath, path: PosixPath) -> PosixPath {
        path.isAbsolute ? path : PosixPath(isAbsolute: folder.isAbsolute, parts: folder.parts + path.parts)
    }

    static func / (folder: PosixPath, path: String) -> PosixPath { folder / PosixPath(path) }

    /// This path from inside the folder; nil when it is not in it.
    func relative(to folder: PosixPath) -> PosixPath? {
        guard isAbsolute == folder.isAbsolute, parts.starts(with: folder.parts) else { return nil }
        return PosixPath(isAbsolute: false, parts: Array(parts.dropFirst(folder.parts.count)))
    }

    /// The way to it from a folder, both of them absolute (os.path.relpath).
    func from(_ folder: PosixPath) -> String {
        let shared = zip(parts, folder.parts).prefix { $0 == $1 }.count
        let way = Array(repeating: ExactText(".."), count: folder.parts.count - shared) + parts.dropFirst(shared)
        return PosixPath(isAbsolute: false, parts: way).text
    }

    // MARK: On the disk

    /// What stat or lstat says of it; nil when there is nothing there, or nothing we may see.
    private func status(_ look: (UnsafePointer<CChar>, UnsafeMutablePointer<stat>) -> Int32) -> stat? {
        var found = stat()
        return look(text, &found) == 0 ? found : nil
    }

    private var followed: stat? { status { stat($0, $1) } }
    var exists: Bool { followed != nil }

    /// Nothing is there. An error when that cannot be told: a disk that refuses, or does not answer, may hold it.
    func isMissing() throws -> Bool {
        var found = stat()
        if stat(text, &found) == 0 { return false }
        guard [ENOENT, ENOTDIR, ELOOP, EBADF].contains(errno) else { throw FileError(self) }
        return true
    }

    var size: Int64? { followed?.st_size }
    /// Its contents are not on this Mac: whoever reads it waits for them to come down.
    var isInTheCloud: Bool { followed.map { $0.st_flags & UInt32(SF_DATALESS) != 0 } ?? false }
    /// It is a file, and we may read it.
    var isReadable: Bool { isFile && access(text, R_OK) == 0 }
    var isFolder: Bool { followed.map { $0.st_mode & S_IFMT == S_IFDIR } ?? false }
    var isFile: Bool { followed.map { $0.st_mode & S_IFMT == S_IFREG } ?? false }
    /// When it was last written, in nanoseconds.
    var modified: Int64? { followed.map { Int64($0.st_mtimespec.tv_sec) * 1_000_000_000 + Int64($0.st_mtimespec.tv_nsec) } }
    /// When it came to this disk or was last renamed or written, in seconds.
    var changed: Double? { followed.map { Double($0.st_ctimespec.tv_sec) + 1e-9 * Double($0.st_ctimespec.tv_nsec) } }
    var isLink: Bool { status { lstat($0, $1) }.map { $0.st_mode & S_IFMT == S_IFLNK } ?? false }

    /// What a link says it leads to.
    var linkedTo: ExactText? {
        var buffer = [UInt8](repeating: 0, count: Int(PATH_MAX))
        let count = readlink(text, &buffer, buffer.count)
        return count < 0 ? nil : ExactText(String(decoding: buffer.prefix(count), as: UTF8.self))
    }

    private var linkTarget: PosixPath? { linkedTo.map { PosixPath($0.string) } }

    /// The path with its links followed, as Python's os.path.realpath: parts that do not exist stay as written,
    /// so does the case of the letters (realpath(3) would correct it, and the library would have another id),
    /// and a link that leads back to itself stays a link.
    func resolved() -> PosixPath {
        enum Step { case part(ExactText), followed(PosixPath) }
        let start = isAbsolute ? self : PosixPath(FileManager.default.currentDirectoryPath) / self
        var steps = start.parts.reversed().map { Step.part($0) }
        var path = PosixPath.root, seen: [PosixPath: PosixPath?] = [:]
        while let step = steps.popLast() {
            switch step {
            case .followed(let link): seen[link] = .some(path)
            case .part(".."): path = path.parent
            case .part(let name):
                let here = PosixPath(isAbsolute: true, parts: path.parts + [name])
                if let known = seen[here] {
                    path = known ?? here
                } else if here.isLink, let target = here.linkTarget {
                    seen[here] = .some(nil)
                    if target.isAbsolute { path = .root }
                    steps.append(.followed(here))
                    steps.append(contentsOf: target.parts.reversed().map { .part($0) })
                } else {
                    path = here
                }
            }
        }
        return path
    }
}
