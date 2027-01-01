import Foundation

/// Recognises the text of scanned pages, one book at a time (Engine/ocr.py). What the text step found to be mostly
/// pictures is marked as pending beside the book's text; a book read before there were marks is looked at here once.
/// Recognised pages take the place of the empty ones, and the next index pass picks them up.
struct ScanRecognition {
    /// Asking whether the library changed looks through the whole of it.
    private static let stopCheckEvery = 50
    /// A book whose recognition failed (the Mac slept, the helper took too long) is tried again after a while, so many
    /// times in all.
    static let retryAfter = 12.0 * 3600, maxAttempts: Int64 = 3

    private struct Waiting { let share: Double, book: TextReading.Book, files: [String] }

    private let home: EngineHome, reader: PageReader

    /// Nil when the app gave no helper.
    init?(home: EngineHome) {
        guard let reader = PageReader(home: home) else { return nil }
        (self.home, self.reader) = (home, reader)
    }

    /// Recognises the books that wait, until done or shouldStop(); onBook() runs after each. Returns how many.
    @discardableResult
    func run(shouldStop: () -> Bool, onBook: () throws -> Void) throws -> Int {
        let journal = Journal(home: home), waiting = try pending(TextReading.Book.all(home: home), shouldStop)
        let runs = waiting.compactMap { item in reader.arguments(for: item.book).map { (book: item.book, files: item.files, arguments: $0) } }
        // Always said, so that the app's notice goes away once Tesseract is installed.
        say("@ocr-waiting \(waiting.count - runs.count)")
        if waiting.count > runs.count {
            journal.note("\(waiting.count - runs.count) books with Greek titles wait for Tesseract (brew install tesseract tesseract-lang)")
        }
        var done = 0
        for (n, run) in runs.enumerated() {
            if shouldStop() { break }
            say("@ocr \(n) \(runs.count)")
            guard let line = try autoreleasepool(invoking: { try recognise(run.book, run.files, run.arguments) }) else {
                journal.note("text recognition waits, the book is out of reach: \(run.book.key.string)")
                continue
            }
            journal.note(line)
            done += 1
            try onBook()
        }
        return done
    }

    /// What came of it, for the log; nil when the book went out of reach, which says nothing about the book.
    private func recognise(_ book: TextReading.Book, _ files: [String], _ arguments: [String]) throws -> String? {
        let cache = TextCache(key: book.key, home: home), before = cache.recognitionNote()
        func isAway() -> Bool { files.contains { !home.folders.place($0).exists } }
        do {
            let found = try reader.read(files, arguments)
            if isAway() { return nil }
            try cache.write(CachedPage.merged(CachedPage.all(cache), found.pages))
            if let why = found.cutShort {
                try cache.write(note: Self.failed(before, files, why))
                return "text recognition failed: \(book.key.string): \(why)"
            }
            try cache.write(.done)
            return "text recognised: \(book.key.string) (\(found.pages.count) pages)"
        } catch where DiskFull.isCause(of: error) {
            throw error  // it says nothing about the book, whose turn comes again once there is room
        } catch {
            if isAway() { return nil }
            try cache.write(note: Self.failed(before, files, "\(type(of: error)): \(error.localizedDescription)"))
            return "text recognition failed: \(book.key.string): \(error.localizedDescription)"
        }
    }

    /// The note of an attempt that failed, with what another one needs.
    private static func failed(_ before: JSONObject, _ files: [String], _ why: String) -> JSONObject {
        JSONObject([("state", .string("failed")), ("error", .string(why)), ("files", .strings(files)), ("share", before["share"] ?? .integer("0")),
                    ("attempts", .number((before["attempts"]?.integer ?? 0) &+ 1)), ("at", .double(secondsNow()))])
    }

    // MARK: What waits

    /// The books to recognise, those that are scans through and through before picture books with a few captions to find.
    private func pending(_ books: [TextReading.Book], _ shouldStop: () -> Bool) throws -> [Waiting] {
        var waiting: [Waiting] = [], assessed = 0
        for book in books where !book.isOutOfReach(home) {  // a failure to open it now would count as an attempt
            let cache = TextCache(key: book.key, home: home)
            var note = cache.recognitionNote()
            if note.keys.isEmpty, cache.text.exists {
                assessed += 1
                if assessed.isMultiple(of: Self.stopCheckEvery), shouldStop() { break }
                note = assess(book, cache)
                if book.isOutOfReach(home) { continue }  // judged by files that were no longer there
                try cache.write(note: note)
            } else if Self.isRetryDue(note), note["files"]?.strings?.isEmpty != false, cache.text.exists {
                // Failed before failures kept their files: the book is looked at again, and the attempt counted.
                let attempts = (note["attempts"]?.integer ?? 1) &+ 1
                note = assess(book, cache)
                note["attempts"] = .number(attempts)
                try cache.write(note: note)
            }
            guard note["state"]?.string == "pending" || Self.isRetryDue(note), let files = note["files"]?.strings, !files.isEmpty else { continue }
            waiting.append(Waiting(share: note["share"]?.number ?? 0, book: book, files: files))
        }
        return waiting.enumerated().sorted { ($0.element.share, $0.offset) < ($1.element.share, $1.offset) }.map(\.element)
    }

    private static func isRetryDue(_ note: JSONObject) -> Bool {
        note["state"]?.string == "failed" && note["attempts"]?.integer ?? 1 < maxAttempts && secondsNow() - (note["at"]?.number ?? 0) >= retryAfter
    }

    /// Whether a book whose text was read before there were marks is a scan. One that cannot be read must not stop the
    /// others.
    private func assess(_ book: TextReading.Book, _ cache: TextCache) -> JSONObject {
        do {
            let pdfs = book.files.filter { $0.pythonLowercased.ends(with: ".pdf") }.map(home.folders.place).filter(home.folders.holds)
            guard !pdfs.isEmpty, book.markdown.isEmpty, cache.text.exists else { return Recognition.none.note }
            // The cache does not say which PDF a page came from; with several, the text is counted for each.
            let withText = try CachedPage.all(cache).count { $0.source == "pdf" && $0.text.codePoints >= Recognition.minText }
            return Recognition.wanted(try pdfs.map { pdf in
                Recognition.Scan(name: home.folders.relative(pdf) ?? pdf.text, pages: try reader.pageCount(pdf), withText: withText)
            }).note
        } catch {
            return JSONObject([("state", .string("failed")), ("error", .string("\(type(of: error)): \(error.localizedDescription)")), ("at", .double(secondsNow()))])
        }
    }
}
