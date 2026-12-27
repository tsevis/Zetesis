import Foundation

/// What a folder holds, counted from its file names before the engine reads anything: the books Zetesis
/// reads, and those that must become PDF first.
struct FolderSurvey: Sendable, Equatable {
    /// Books to read, by file extension.
    private(set) var ready: [String: Int] = [:]
    /// Books Biblioteca can turn into PDF, without those that already have a readable copy beside them.
    private(set) var convertible: [URL] = []
    /// Books neither app reads (Kindle's protected and newer formats).
    private(set) var unreadable = 0

    var readyCount: Int { ready.values.reduce(0, +) }

    /// What the engine reads (Engine/inventory.py, BOOK_EXT). Text files are left out of the count:
    /// only some of them are books, and the engine decides which.
    static let readable: Set = ["pdf", "epub", "djvu", "docx", "doc", "rtf", "odt"]
    /// What Biblioteca reads and Zetesis does not (biblioteca, BookFormat).
    static let forBiblioteca: Set = ["mobi", "prc", "azw", "fb2", "cbz", "xps", "oxps"]
    static let unknown: Set = ["azw3", "kfx", "lit"]
    private static let skipped: Set = ["_SEARCH", "_ΘΕΜΑΤΑ", "_Topics", AsideFolder.name]

    static func + (a: FolderSurvey, b: FolderSurvey) -> FolderSurvey {
        FolderSurvey(ready: a.ready.merging(b.ready, uniquingKeysWith: +), convertible: a.convertible + b.convertible,
                     unreadable: a.unreadable + b.unreadable)
    }

    init() {}

    private init(ready: [String: Int], convertible: [URL], unreadable: Int) {
        (self.ready, self.convertible, self.unreadable) = (ready, convertible, unreadable)
    }

    /// Reads every folder's list of names; `readsDjVu` is false on a Mac without djvutxt.
    init(of folder: URL, readsDjVu: Bool) {
        let readable = readsDjVu ? Self.readable : Self.readable.subtracting(["djvu"])
        let forBiblioteca = readsDjVu ? Self.forBiblioteca : Self.forBiblioteca.union(["djvu"])
        // One book in two readable formats, side by side, is one book.
        var books: [String: String] = [:], others: [String: URL] = [:]
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                   options: [.skipsHiddenFiles, .skipsPackageDescendants])
        while let file = files?.nextObject() as? URL {
            if Task.isCancelled { return }
            if Self.skipped.contains(file.lastPathComponent) { files?.skipDescendants() }
            let kind = file.pathExtension.lowercased(), name = file.deletingPathExtension().path
            if readable.contains(kind) {
                if books[name] == nil || kind == "pdf" { books[name] = kind }
            } else if forBiblioteca.contains(kind) {
                others[name] = file
            } else if Self.unknown.contains(kind) {
                unreadable += 1
            }
        }
        ready = Dictionary(books.values.map { ($0, 1) }, uniquingKeysWith: +)
        convertible = others.filter { books[$0.key] == nil }.values.sorted { $0.path < $1.path }
    }

    /// "1,748 PDF · 23 EPUB", the most frequent first.
    var formats: String { Self.list(ready) }
    /// "31 MOBI · 7 FB2"
    var convertibleFormats: String {
        Self.list(Dictionary(convertible.map { ($0.pathExtension.lowercased(), 1) }, uniquingKeysWith: +))
    }

    private static func list(_ counts: [String: Int]) -> String {
        counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .map { "\($0.value.formatted()) \($0.key.uppercased())" }.joined(separator: " · ")
    }
}
