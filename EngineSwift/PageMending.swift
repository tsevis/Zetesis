import Foundation

/// Reads again, from their picture, the pages whose own text cannot be read (Engine/mend.py). A few pages of a book are
/// read first, and the rest only if those came out better. A new reading takes a page's place only when it is clearly
/// better; the PDF is never touched. A book judged once is marked, until its files change.
struct PageMending {
    /// Raise it, here and in Engine/mend.py, when the rules change: every book is then judged again.
    private static let rule: Int64 = 1
    private static let minLibraryPages = 20_000
    private static let probePages = 6, minProbeBetter = 2
    private static let stopCheckEvery = 60.0
    /// Several books failing one after the other: the system's text recognition is not answering.
    private static let maxFailuresInARow = 3

    private struct Result { var pages = 0, cutShort: String? }

    private let home: EngineHome, reader: PageReader

    /// Nil when the app gave no helper.
    init?(home: EngineHome) {
        guard let reader = PageReader(home: home) else { return nil }
        (self.home, self.reader) = (home, reader)
    }

    /// Judges the books not judged yet, until done or shouldStop(); onBook() runs after each that changed. Returns how
    /// many changed.
    @discardableResult
    func run(minLibraryPages: Int = minLibraryPages, shouldStop: () -> Bool, onBook: () throws -> Void) throws -> Int {
        let todo = try TextReading.Book.all(home: home).compactMap { book in isDue(book) ? reader.arguments(for: book).map { (book, $0) } : nil }
        guard !todo.isEmpty, let words = try LibraryWords(home: home, minPages: minLibraryPages) else { return 0 }
        let journal = Journal(home: home)
        var changed = 0, failures = 0, asked = ContinuousClock.now - .seconds(Self.stopCheckEvery)
        for (n, (book, arguments)) in todo.enumerated() {
            if ContinuousClock.now - asked >= .seconds(Self.stopCheckEvery) {
                if shouldStop() { break }
                asked = .now
            }
            say("@books \(n) \(todo.count)")
            let result = try autoreleasepool { try mend(book, arguments, words) }
            failures = result.cutShort == nil ? 0 : failures + 1
            if let why = result.cutShort { journal.note("reading garbled pages again failed: \(book.key.string): \(why)") }
            if result.pages > 0 {
                changed += 1
                journal.note("garbled text read again: \(book.key.string) (\(result.pages) pages)")
                try onBook()
            }
            if failures == Self.maxFailuresInARow {
                journal.note("text recognition is not answering; the other books wait for the next update")
                break
            }
        }
        return changed
    }

    // MARK: One book

    private func mend(_ book: TextReading.Book, _ arguments: [String], _ words: LibraryWords) throws -> Result {
        let cache = TextCache(key: book.key, home: home), note = cache.recognitionNote()
        do {
            var rows: [CachedPage] = [], found = PageReader.Found()
            if let pdf = onlyPDF(of: book) {
                rows = try CachedPage.all(cache)
                let judge = PageJudge(rows, pagesWith: words.pages)
                let garbled = try judge.garbled(rows, begun: Self.lastFailure(note) != nil)
                if !garbled.isEmpty { found = try better(home.folders.place(pdf), garbled, arguments, judge) }
            }
            // What was read of a disk that went away says nothing about the book.
            if book.isOutOfReach(home) { return Result() }
            if !found.pages.isEmpty { try cache.write(CachedPage.merged(rows, found.pages)) }
            try cache.write(note: Self.marked(note, cutShort: found.cutShort))
            return Result(pages: found.pages.count, cutShort: found.cutShort)
        } catch where DiskFull.isCause(of: error) {
            throw error  // it says nothing about the book, whose turn comes again once there is room
        } catch {
            if book.isOutOfReach(home) { return Result() }
            let why = "\(type(of: error)): \(error.localizedDescription)"
            try cache.write(note: Self.marked(cache.recognitionNote(), cutShort: why))
            return Result(cutShort: why)
        }
    }

    /// The new readings to keep.
    private func better(_ pdf: PosixPath, _ garbled: [(page: Int64, reading: PageJudge.Reading)], _ arguments: [String], _ judge: PageJudge) throws -> PageReader.Found {
        let old = Dictionary(uniqueKeysWithValues: garbled.map { ($0.page, $0.reading) }), pages = garbled.map(\.page)
        func read(_ pages: [Int64]) throws -> PageReader.Found {
            var found = try reader.read(pages, of: pdf, arguments)
            found.pages = try found.pages.filter { page, text in try old[page].map { try judge.measure(text).isBetter(than: $0) } ?? false }
            return found
        }
        let probe = pages.evenly(Self.probePages), rest = pages.filter { !probe.contains($0) }
        let first = try read(probe)
        if first.cutShort != nil || rest.isEmpty || first.pages.count < Self.minProbeBetter { return first }
        let second = try read(rest)
        return PageReader.Found(pages: first.pages.merging(second.pages) { $1 }, cutShort: second.cutShort)
    }

    /// The book's PDF; nil when there are several, since the cache does not say which one a page came from.
    private func onlyPDF(of book: TextReading.Book) -> String? {
        let pdfs = book.files.filter { $0.pythonLowercased.ends(with: ".pdf") && home.folders.holds(home.folders.place($0)) }
        return pdfs.count == 1 ? pdfs[0] : nil
    }

    // MARK: What was judged

    private func isDue(_ book: TextReading.Book) -> Bool {
        let cache = TextCache(key: book.key, home: home)
        guard !book.isOutOfReach(home), cache.text.exists else { return false }
        let note = cache.recognitionNote()
        guard let state = note["state"]?.string, ["none", "done"].contains(state), note["mended"]?.integer != Self.rule else { return false }
        guard let failure = Self.lastFailure(note) else { return true }
        return failure["attempts"]?.integer ?? 1 < ScanRecognition.maxAttempts
            && secondsNow() - (failure["at"]?.number ?? 0) >= ScanRecognition.retryAfter
    }

    /// The failure of the last reading under these rules.
    private static func lastFailure(_ note: JSONObject) -> JSONObject? {
        note["mend_failed"]?.object.flatMap { $0["rule"]?.integer == rule ? $0 : nil }
    }

    /// The book's note after it was judged, or after a reading that was cut short.
    private static func marked(_ note: JSONObject, cutShort: String?) -> JSONObject {
        let before = lastFailure(note)?["attempts"]?.integer ?? 0
        var note = note
        note["mend_failed"] = nil
        if let cutShort {
            note["mend_failed"] = .object(JSONObject([("rule", .number(rule)), ("attempts", .number(before &+ 1)), ("at", .double(secondsNow())),
                                                      ("error", .string(cutShort))]))
        } else {
            note["mended"] = .number(rule)
        }
        return note
    }
}
