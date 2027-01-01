import Foundation

/// What the files of a book hold, kept beside its text: a book whose file went elsewhere is known by it again, and so is
/// a file that was corrected and kept its size. The note stays after the book is gone, for as long as it has a topic.
struct BookMarks: Codable {
    struct File: Codable, Equatable {
        let path: String, modified: Int64, mark: FileMark
    }

    /// Of a file that is to be looked at again whatever its time says.
    private static let noTime: Int64 = -1
    /// Some disks keep the time of a file in steps of two seconds: what is written later in the same step leaves it as it is.
    private static let fresh: Int64 = 3_000_000_000
    /// Plain text has no table or number at its end that changes with any word of it.
    private static let plain: Set<String> = [".txt", ".md", ".rtf", ".doc"]

    let key: String, files: [File]
    /// The book that was given the topic of this one, which is gone.
    private(set) var heir: String?

    var marks: Set<FileMark> { Set(files.map(\.mark)) }
    private var own: Set<FileMark> { Set(files.filter { PosixPath($0.path).kind != FolderWalk.markdown }.map(\.mark)) }

    /// They are the same book. Converters put pages of their own in many folders: one Markdown file in common says nothing.
    func isAlike(_ other: BookMarks) -> Bool {
        own.isEmpty && other.own.isEmpty ? marks == other.marks && !marks.isEmpty : !own.isDisjoint(with: other.own)
    }

    func leaving(to heir: String?) -> BookMarks {
        var next = self
        next.heir = heir
        return next
    }

    // MARK: Looking

    /// Looks at the files of a book that have another time than they had. When one of the same size holds something else, the
    /// text of the book is not trusted any more, unless only notes were written in it (`isRead`). `present`: the books there are.
    static func look(at key: ExactText, files paths: [String], home: EngineHome, present: Set<ExactText>, isRead: Bool = false) throws {
        let old = read(key, home: home), before = Dictionary((old?.files ?? []).map { (ExactText($0.path), $0) }) { first, _ in first }
        let files = paths.compactMap { path in
            let known = before[ExactText(path)], file = home.folders.place(path)
            return file.isReadable && home.folders.holds(file) ? now(path, at: file, known) ?? known : nil
        }
        let isCorrected = files.contains { file in
            before[ExactText(file.path)].map { $0.mark != file.mark && $0.mark.size == file.mark.size } ?? false
        }
        // First of the two: were the update to end here, the next one would not see the change again.
        if isCorrected, !isRead { try TextCache(key: key, home: home).forget() }
        // Both are there: they are two books again.
        let heir = old?.heir.flatMap { present.contains(ExactText($0)) ? nil : $0 }
        if files != old?.files || heir != old?.heir { try BookMarks(key: key.string, files: files, heir: heir).save(home: home) }
    }

    /// Nil when it could not be looked at, or was written meanwhile.
    private static func now(_ path: String, at file: PosixPath, _ known: File?) -> File? {
        // One that is only in the cloud now would come down to be looked at, and with it the whole library.
        guard let size = file.size, let modified = file.modified, !file.isInTheCloud else { return nil }
        if let known, known.modified == modified, known.mark.size == size { return known }
        guard let mark = FileMark(of: URL(filePath: file.text), whole: plain.contains(file.kind)), mark.size == size, file.modified == modified else { return nil }
        let isSettled = modified < Int64(Date().timeIntervalSince1970 * 1e9) - fresh
        return File(path: path, modified: isSettled ? modified : noTime, mark: mark)
    }

    // MARK: Keeping

    private static func place(_ key: ExactText, _ home: EngineHome) -> PosixPath { home.marksFolder / "\(TextCache(key: key, home: home).name).json" }

    /// Nil when there is none, or it cannot be read: it is made anew from the files.
    static func read(_ key: ExactText, home: EngineHome) -> BookMarks? {
        guard let data = try? place(key, home).contents() else { return nil }
        return try? JSONDecoder().decode(BookMarks.self, from: data)
    }

    func save(home: EngineHome) throws {
        try home.marksFolder.makeOwnFolder()
        try SafeWrite.write(JSONEncoder().encode(self), to: Self.place(ExactText(key), home))
    }

    /// Removes the notes of all books but these.
    static func prune(keeping keys: Set<ExactText>, home: EngineHome) throws {
        guard try !home.marksFolder.isMissing() else { return }
        try home.marksFolder.makeOwnFolder()
        let kept = Set(keys.map { place($0, home).name })
        for name in try FileManager.default.contentsOfDirectory(atPath: home.marksFolder.text) where !kept.contains(name) {
            guard unlink((home.marksFolder / name).text) == 0 || errno == ENOENT else { throw FileError(home.marksFolder / name) }
        }
    }
}
