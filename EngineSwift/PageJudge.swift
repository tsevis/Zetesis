/// Judges whether a page's text can be read, by its words: which of them do other books of this library have? A page
/// can carry text that finds nothing: its letters stand apart ("r e p r o d u c t i o n"), its font names the wrong
/// letters, or an old program read its scan badly (Engine/mend.py, where the limits are explained).
struct PageJudge {
    /// What a page's text is made of.
    struct Reading: Equatable {
        var words = 0, alone = 0, long = 0, real = 0, letters = 0

        private static let minWords = 40, maxAloneShare = 0.4, minRealShare = 0.7
        private static let minGain = 1.25, minGainWords = 10, minLettersKept = 0.7

        var isGarbled: Bool {
            words >= Self.minWords && (Double(alone) > Double(words) * Self.maxAloneShare || Double(real) < Double(long) * Self.minRealShare)
        }

        /// Clearly more real words, most of its words real, and no large part of the page's text missing.
        func isBetter(than old: Reading) -> Bool {
            Double(real) >= Double(old.real) * Self.minGain && real - old.real >= Self.minGainWords
                && Double(real) >= Double(long) * Self.minRealShare && Double(letters) >= Double(old.letters) * Self.minLettersKept
        }
    }

    /// Shorter "words" turn up in any garble.
    private static let longWord = 4
    /// A word is real when so many pages of other books have it.
    static let knownPages = 20
    private static let samplePages = 40, minGarbledShare = 0.1, minGarbledPages = 3

    let isReal: (String) throws -> Bool

    init(isReal: @escaping (String) throws -> Bool) { self.isReal = isReal }

    /// The judge of a book, whose own garble the index holds too. pagesWith: how many pages of the library have a word.
    init(_ rows: [CachedPage], pagesWith: @escaping (String) throws -> Int) {
        // Each page once, though the cache can hold it twice (the PDF's text and Markdown): the index holds one.
        var pages: [Int64: Set<String>] = [:], own: [String: Int] = [:]
        for row in rows { pages[row.number, default: []].formUnion(Self.words(row.text)) }
        for words in pages.values { for word in words { own[word, default: 0] += 1 } }
        isReal = { [own] word in
            let count = try pagesWith(word)
            return count == .max || count - own[word, default: 0] >= Self.knownPages
        }
    }

    /// The words of a text as the index holds them.
    static func words(_ text: String) -> [String] {
        text.folded.pythonLowercased.unicodeScalars.split { !$0.isWordLetter }.map { String($0) }
    }

    func measure(_ text: String) throws -> Reading {
        var reading = Reading()
        for word in Self.words(text) {
            let length = word.codePoints
            reading.words += 1
            reading.letters += length
            if length == 1 { reading.alone += 1 }
            guard length >= Self.longWord else { continue }
            reading.long += 1
            if try isReal(word) { reading.real += 1 }
        }
        return reading
    }

    /// The pages worth reading again, in the book's order; none when a sample shows hardly any. begun: an earlier reading
    /// of the book was cut short, so what is left of its garble counts, however little.
    func garbled(_ rows: [CachedPage], begun: Bool) throws -> [(page: Int64, reading: Reading)] {
        let printed = rows.filter { $0.source == "pdf" }, sample = printed.evenly(Self.samplePages)
        if !begun, Double(try sample.count { try measure($0.text).isGarbled }) <= Double(sample.count) * Self.minGarbledShare { return [] }
        var order: [Int64] = [], readings: [Int64: Reading] = [:]
        for row in printed where readings.updateValue(try measure(row.text), forKey: row.number) == nil { order.append(row.number) }
        let garbled = order.compactMap { page in readings[page].flatMap { $0.isGarbled ? (page: page, reading: $0) : nil } }
        return begun || garbled.count >= Self.minGarbledPages ? garbled : []
    }
}

extension Array {
    /// So many of the items, spread over all of them.
    func evenly(_ wanted: Int) -> [Element] {
        count <= wanted ? self : (0..<wanted).map { self[Int((Double($0) + 0.5) * Double(count) / Double(wanted))] }
    }
}

/// How many pages of the index have a word.
final class LibraryWords {
    /// Counting every page that has "with" takes longer than judging a book: past so many, a word is simply common.
    private static let common = 2000, remembered = 200_000

    private let db: Database
    private var known: [String: Int] = [:]

    /// Nil when the library has fewer pages than this: it knows too few words to judge by.
    init?(home: EngineHome, minPages: Int) throws {
        guard let path = try IndexFile.current(home: home) else { return nil }
        db = try Database(path)
        try db.script("PRAGMA query_only = 1")
        guard let pages = try db.run("SELECT count(*) FROM pages").first?.first?.integer, pages >= minPages else { return nil }
    }

    /// .max for a common word.
    func pages(with word: String) throws -> Int {
        if let count = known[word] { return count }
        let found = try db.run("SELECT count(*) FROM (SELECT rowid FROM pages_fts WHERE pages_fts MATCH ? LIMIT ?)",
                               [.string("\"\(word)\""), .integer(Int64(Self.common))]).first?.first?.integer ?? 0
        if known.count >= Self.remembered { known.removeAll(keepingCapacity: true) }
        let count = found == Self.common ? Int.max : Int(found)
        known[word] = count
        return count
    }
}
