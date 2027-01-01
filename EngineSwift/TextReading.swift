import Foundation

/// Reads every book whose files are not the ones its text was read from (main of Engine/extract.py), and the titles
/// that books give themselves.
enum TextReading {
    /// A book whose files could not be read for a reason that may pass is read this many times in all.
    private static let maxAttempts = 3
    private static let readers = 4

    struct NotUnderstood: LocalizedError {
        var errorDescription: String? { "the inventory is not in the form expected" }
    }

    struct Book {
        let id: String, key: ExactText, title: String, author: String, files: [String], markdown: [String]

        init(_ json: JSONValue) throws {
            guard let book = json.object, case .integer(let id) = book["id"], let key = book["key"]?.string, let author = book["author"]?.string,
                  let files = book["files"]?.strings, let markdown = book["md"]?.strings else { throw NotUnderstood() }
            (self.id, self.key, self.author, self.files, self.markdown) = (id, ExactText(key), author, files, markdown)
            title = book["title"]?.string ?? ""
        }

        /// The books of the inventory.
        static func all(home: EngineHome) throws -> [Book] {
            guard let list = try JSONReader.read(home.inventory.contents()).array else { throw NotUnderstood() }
            return try list.map(Book.init)
        }

        /// A file of it cannot be reached now: its disk went away, it was deleted since the library listed it, or we may
        /// not read it. What was read from it before still holds.
        func isOutOfReach(_ home: EngineHome) -> Bool { files.contains { !home.folders.place($0).isReadable } }
    }

    private enum Outcome {
        case cached([String])
        case read(pages: Int, errors: [String])
    }

    /// Reads every stale book; returns how many were read.
    static func run(home: EngineHome) throws -> Int {
        try home.textFolder.makeOwnFolder()
        let books = try Book.all(home: home)
        try prune(books, home: home)
        let present = Set(books.map(\.key))
        if let topics = try? Topics(home: home) { try BookMarks.prune(keeping: present.union(topics.keys), home: home) }
        let read = Counter()
        try sideBySide(books, atOnce: Self.readers) { book in
            switch try outcome(of: book, present: present, home: home) {
            case .cached(let errors): try note(errors, of: book, home: home)
            case .read(let pages, let errors):
                try note(errors, of: book, home: home)
                read.add()
                say("text: book \(book.id) (\(pages) pages)")
            }
        }
        say("\(books.count)/\(books.count) done")
        try refreshTitles(books, home: home)
        return read.count
    }

    private static func note(_ errors: [String], of book: Book, home: EngineHome) throws {
        guard !errors.isEmpty else { return }
        try SafeWrite.append(errors.map { "ERROR book \(book.id): \($0)\n" }.joined(), to: home.readingLog)
    }

    /// Removes the text of books that are no longer in the library.
    private static func prune(_ books: [Book], home: EngineHome) throws {
        let kept = Set(books.map { TextCache(key: $0.key, home: home).name })
        for file in try FileManager.default.contentsOfDirectory(atPath: home.textFolder.text) {
            let (stem, ending) = PosixPath.split(file)
            guard TextCache.endings.contains(ending), !kept.contains(stem) else { continue }
            guard unlink((home.textFolder / file).text) == 0 || errno == ENOENT else { throw FileError(home.textFolder / file) }
        }
    }

    // MARK: One book

    private static func isOutOfReach(_ book: Book, _ home: EngineHome) -> Bool {
        (book.files + book.markdown).contains { !home.folders.place($0).isReadable }
    }

    /// The book is not read now: a part of it is out of reach, and what was read of it before is worth more than the
    /// rest. A new book is read from what is there, and again when the rest is back.
    private static func mustWait(_ book: Book, _ cache: TextCache, _ home: EngineHome) -> Bool {
        let isThere = (book.files + book.markdown).map { home.folders.place($0).isReadable }
        return !isThere.contains(true) || (isThere.contains(false) && cache.text.exists)
    }

    private static func outcome(of book: Book, present: Set<ExactText>, home: EngineHome) throws -> Outcome {
        let cache = TextCache(key: book.key, home: home)
        let listed = (book.files + book.markdown).map(home.folders.place)
        for file in listed where file.exists && !file.isReadable { complain("a book's file may not be read: \(file.text)") }
        let files = listed.filter { $0.isReadable && home.folders.holds($0) }
        let now = TextCache.sources(of: book.files + book.markdown, in: home.folders)
        if mustWait(book, cache, home) { return .cached([]) }
        try BookMarks.look(at: book.key, files: book.files + book.markdown, home: home, present: present)
        if try cache.isFresh(now) { return .cached([]) }
        var reading = Reading()
        for file in files { autoreleasepool { reading.read(file, home: home) } }
        // The disk went away meanwhile: what came out is no reading of the book, and what was read before, recognised
        // pages with it, stays. The next update that finds the book reads it.
        if mustWait(book, cache, home) { return .cached(reading.errors) }
        // Noted by what the files were before they were read: one that changed meanwhile is read again by the next update.
        let before = cache.lastAttempt(), isRetry = before?.of == now, attempts = isRetry ? (before?.count ?? 1) + 1 : 1
        var rows = reading.pages.map(\.json)
        // Books with a Markdown folder already carry recognised text; recognition would only compete with it.
        var recognition = book.markdown.isEmpty ? reading.recognition : Recognition.none
        if isRetry, cache.isRecognised() {
            // The same files as last time: the pages recognised since then still hold.
            (rows, recognition) = (Recognition.keep(cache.rows(), in: rows), .done)
        }
        try cache.distrust()
        try cache.write(rows)
        // A timeout, a missing tool or a read error may pass: a note that matches nothing makes the book be read again.
        // A damaged file fails the same way every time, so it stays as it was read.
        if reading.mayPass, attempts < maxAttempts {
            try cache.record(TextCache.Attempt(errors: reading.errors, count: attempts, of: now))
        } else {
            try cache.record(now)
        }
        try cache.write(recognition)
        return .read(pages: rows.count, errors: reading.errors)
    }

    /// What came out of a book's files.
    private struct Reading {
        private(set) var pages: [PageText] = [], errors: [String] = [], mayPass = false
        private var scans: [Recognition.Scan] = []

        var recognition: Recognition { Recognition.wanted(scans) }

        mutating func read(_ file: PosixPath, home: EngineHome) {
            let name = home.folders.relative(file) ?? file.text
            do {
                let reader = BookReader(home: home)
                if file.kind == ".pdf" {
                    let text = try reader.pdfText(file)
                    scans.append(Recognition.Scan(name: name, text: text))
                    pages += BookReader.pages("pdf", text)
                } else {
                    pages += try reader.pages(file) ?? []
                }
            } catch {
                mayPass = mayPass || error is FileError || error is HelperProgram.TooSlow || error is HelperProgram.Missing || error is CocoaError
                errors.append("\(name): \(type(of: error)): \(error.localizedDescription)")
            }
        }
    }

    // MARK: Titles

    /// Embedded titles for the books whose file name names no author, read once per set of files.
    private static func refreshTitles(_ books: [Book], home: EngineHome) throws {
        let kept = try? JSONReader.read(home.metadata.contents()).object, known = kept ?? JSONObject()
        let wanted = books.filter { $0.author.isEmpty && !$0.files.isEmpty }
        let found = Titles()
        let unread = wanted.filter { known[$0.key]?.object?["files"]?.strings.map { $0.map { ExactText($0) } } != $0.files.map { ExactText($0) } }
        try sideBySide(unread, atOnce: Self.readers) { book in
            let files = book.files.filter { home.folders.place($0).isReadable }
            let title = EmbeddedTitle.read(files.map(home.folders.place).filter(home.folders.holds), home: home)
            // A book whose disk went away has shown no title: it is asked again, and so are the files that are missing now.
            if title != nil || !isOutOfReach(book, home) { found.set(book.key, json(title, files)) }
        }
        let keys = Set(wanted.map(\.key)), read = found.all
        let before = known.keys.compactMap { key in known[key].map { (key, $0) } }
        let new = wanted.compactMap { book in read[book.key].map { (book.key, $0) } }
        let current = JSONObject((before + new).filter { keys.contains($0.0) })
        let isDamaged = try kept == nil && !home.metadata.isMissing()
        if current != known || isDamaged { try SafeWrite.write(JSONWriter.write(.object(current), indent: 1), to: home.metadata) }
    }

    private static func json(_ title: EmbeddedTitle?, _ files: [String]) -> JSONValue {
        var entry = JSONObject()
        if let title {
            entry = JSONObject([("title", .string(title.title)), ("author", .string(title.author)), ("subjects", .strings(title.subjects))])
        }
        entry["files"] = .strings(files)
        return .object(entry)
    }
}

extension TextReading.Book: Sendable {}

private struct Counter: Sendable {
    private let value = Locked(0)
    var count: Int { value.use { $0 } }
    func add() { value.use { $0 += 1 } }
}

private struct Titles: Sendable {
    private let titles = Locked<[ExactText: JSONValue]>([:])
    var all: [ExactText: JSONValue] { titles.use { $0 } }
    func set(_ key: ExactText, _ title: JSONValue) { titles.use { $0[key] = title } }
}

/// A line for the app, which follows the update by them. When nobody reads them any more the app is gone, crashed
/// perhaps, and the work it began ends too: it would hold up the next update for hours.
func say(_ line: String) {
    let bytes = Array((line + "\n").utf8)
    if write(STDOUT_FILENO, bytes, bytes.count) < 0, errno == EPIPE { kill(getpid(), SIGTERM) }
}
