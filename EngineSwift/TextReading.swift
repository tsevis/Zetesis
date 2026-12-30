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
        let id: String, key: ExactText, author: String, files: [String], markdown: [String]

        init(_ json: JSONValue) throws {
            guard let book = json.object, case .integer(let id) = book["id"], let key = book["key"]?.string, let author = book["author"]?.string,
                  let files = book["files"]?.strings, let markdown = book["md"]?.strings else { throw NotUnderstood() }
            (self.id, self.key, self.author, self.files, self.markdown) = (id, ExactText(key), author, files, markdown)
        }
    }

    private enum Outcome {
        case cached([String])
        case read(pages: Int, errors: [String])
    }

    /// Reads every stale book; returns how many were read.
    static func run(home: EngineHome) throws -> Int {
        try home.textFolder.makeOwnFolder()
        guard let list = try JSONReader.read(home.inventory.contents()).array else { throw NotUnderstood() }
        let books = try list.map(Book.init)
        try prune(books, home: home)
        let read = Counter()
        try inParallel(books) { book in
            switch try outcome(of: book, home: home) {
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
        (book.files + book.markdown).contains { !home.folders.place($0).exists }
    }

    /// The book is not read now: a part of it is out of reach, and what was read of it before is worth more than the
    /// rest. A new book is read from what is there, and again when the rest is back.
    private static func mustWait(_ book: Book, _ cache: TextCache, _ home: EngineHome) -> Bool {
        let isThere = (book.files + book.markdown).map { home.folders.place($0).exists }
        return !isThere.contains(true) || (isThere.contains(false) && cache.text.exists)
    }

    private static func outcome(of book: Book, home: EngineHome) throws -> Outcome {
        let cache = TextCache(key: book.key, home: home)
        let files = (book.files + book.markdown).map(home.folders.place).filter(home.folders.holds)
        let now = TextCache.sources(of: book.files + book.markdown, in: home.folders)
        if try mustWait(book, cache, home) || cache.isFresh(now) { return .cached([]) }
        var reading = Reading()
        for file in files { autoreleasepool { reading.read(file, home: home) } }
        // The disk went away meanwhile: what came out is no reading of the book, and what was read before, recognised
        // pages with it, stays. The next update that finds the book reads it.
        if mustWait(book, cache, home) { return .cached(reading.errors) }
        let before = cache.lastAttempt(), after = TextCache.sources(of: book.files + book.markdown, in: home.folders)
        let isRetry = before?.of == after, attempts = isRetry ? (before?.count ?? 1) + 1 : 1
        var rows = reading.pages.map(\.json)
        // Books with a Markdown folder already carry recognised text; recognition would only compete with it.
        var recognition = book.markdown.isEmpty ? reading.recognition : Recognition.none
        if isRetry, cache.isRecognised() {
            // The same files as last time: the pages recognised since then still hold.
            (rows, recognition) = (Recognition.keep(cache.rows(), in: rows), .done)
        }
        try cache.write(rows)
        // A timeout, a missing tool or a read error may pass: a note that matches nothing makes the book be read again.
        // A damaged file fails the same way every time, so it stays as it was read.
        if reading.mayPass, attempts < maxAttempts {
            try cache.record(TextCache.Attempt(errors: reading.errors, count: attempts, of: after))
        } else {
            try cache.record(after)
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
        let known = (try? JSONReader.read(home.metadata.contents()).object) ?? JSONObject()
        let wanted = books.filter { $0.author.isEmpty && !$0.files.isEmpty }
        let found = Titles()
        try inParallel(wanted.filter { known[$0.key]?.object?["files"]?.strings.map { $0.map { ExactText($0) } } != $0.files.map { ExactText($0) } }) { book in
            let title = EmbeddedTitle.read(book.files.map(home.folders.place).filter(home.folders.holds), home: home)
            // A book whose disk went away has shown no title: it is asked again.
            if !isOutOfReach(book, home) { found.set(book.key, json(title, book.files)) }
        }
        let keys = Set(wanted.map(\.key)), read = found.all
        let before = known.keys.compactMap { key in known[key].map { (key, $0) } }
        let new = wanted.compactMap { book in read[book.key].map { (book.key, $0) } }
        let current = JSONObject((before + new).filter { keys.contains($0.0) })
        if current != known { try SafeWrite.write(JSONWriter.write(.object(current), indent: 1), to: home.metadata) }
    }

    private static func json(_ title: EmbeddedTitle?, _ files: [String]) -> JSONValue {
        var entry = JSONObject()
        if let title {
            entry = JSONObject([("title", .string(title.title)), ("author", .string(title.author)), ("subjects", .strings(title.subjects))])
        }
        entry["files"] = .strings(files)
        return .object(entry)
    }

    // MARK: Side by side

    /// Does the work for every item, a few at a time; after a failure starts no other, and throws it.
    private static func inParallel<Item: Sendable>(_ items: [Item], _ work: @escaping @Sendable (Item) throws -> Void) throws {
        let queue = OperationQueue(), failure = Failure()
        queue.maxConcurrentOperationCount = readers
        for item in items {
            queue.addOperation {
                guard failure.first == nil else { return }
                autoreleasepool {
                    do { try work(item) } catch { failure.keep(error) }
                }
            }
        }
        queue.waitUntilAllOperationsAreFinished()
        if let error = failure.first { throw error }
    }
}

extension TextReading.Book: Sendable {}

private final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func use<Result>(_ body: (inout Value) -> Result) -> Result { lock.withLock { body(&value) } }
}

private struct Counter: Sendable {
    private let value = Locked(0)
    var count: Int { value.use { $0 } }
    func add() { value.use { $0 += 1 } }
}

private struct Failure: Sendable {
    private let error = Locked<(any Error)?>(nil)
    var first: (any Error)? { error.use { $0 } }
    func keep(_ new: any Error) { error.use { $0 = $0 ?? new } }
}

private struct Titles: Sendable {
    private let titles = Locked<[ExactText: JSONValue]>([:])
    var all: [ExactText: JSONValue] { titles.use { $0 } }
    func set(_ key: ExactText, _ title: JSONValue) { titles.use { $0[key] = title } }
}

/// A line for the app, which follows the update by them. One that nobody reads any more is not an error.
func say(_ line: String) { _ = try? FileHandle.standardOutput.write(contentsOf: Data((line + "\n").utf8)) }
