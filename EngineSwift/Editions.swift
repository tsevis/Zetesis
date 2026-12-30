import Foundation

/// Whether two files are one edition of a book, told by reading both, page against page (Engine/editions.py). They are
/// called copies only when every sign agrees, and two editions when the imprint says so or the pages differ. Of anything
/// between the two it is not certain, and the person decides.
final class Editions {
    enum Verdict { case copy, edition, unsure }

    private static let minLetters = 3
    /// A page with fewer words tells nothing: a plate, a caption.
    private static let minWords = 40
    /// Words that follow one another, by which a page is found in the other file. On more pages it is a running head.
    private static let runLength = 3, mostPlaces = 3, minRuns = 4
    /// The pages where an edition says which it is.
    private static let front = 12, back = 4
    /// Texts in memory: more than the copies of nearly any book.
    private static let kept = 16
    /// Matched pages further apart than this say nothing of the paging between them.
    private static let near: Int64 = 3

    // All of these are needed for a copy.
    private static let fewestPages = 5, sparePages = 2.0, spareShare = 0.05, whole = 0.97
    private static let sameWords = 0.9, worstWords = 0.8, inStep = 0.9
    // Any of these is enough for two editions, where both files have enough text to tell.
    private static let enoughPages = 20, fewInCommon = 0.4, otherWords = 0.6, outOfStep = 0.7
    /// Of the shorter page's words are in the longer one: one text on larger pages, or two pages in one scan.
    private static let reflowed = 0.8

    private static let word = Pattern(#"[^\W\d_]+"#)
    private static let ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"]
    /// On folded text: "Second revised edition", "3rd ed.", "2. Auflage", "2e edition", "2η εκδοση".
    private static let edition = Pattern(#"\b("# + ordinals.joined(separator: "|") + #"|revised|enlarged|expanded|new|\d{1,2})(?:st|nd|rd|th|e|eme|a|η)?\b\.?"#
        + #"(?:\s+[^\W\d_]+,?){0,2}?\s+(?:(?:edition|edn|auflage|edizione|edicion|edicao|εκδοση)\b|ed\.)"#)
    private static let copyright = Pattern(#"(?i)(?:©|\(c\)|copyright)[^\n]{0,40}?\b(1[89]\d\d|20\d\d)\b"#)
    private static let arxiv = Pattern(#"(?i)arxiv:\s*\d{4}\.\d{4,5}v(\d+)"#), space = Pattern(#"\s+"#)

    /// What an edition says of itself: its ISBNs, its number, that it is revised, the latest year of its copyright, and
    /// the version of a paper on arXiv.
    private struct Imprint: Equatable {
        let isbns: Set<String>, numbered: Set<Int>, renewed: Set<Letters>, copyright: Int, version: Letters

        init(isbns: Set<String>, _ text: Letters) {
            let named = edition.matches(in: TitleWords.folded(space.replacing(in: text, with: " "))).map { $0[1]! }
            func number(_ name: Letters) -> Int? { ordinals.firstIndex(of: name.string).map { $0 + 1 } ?? name.asNumber }
            self.isbns = isbns
            (numbered, renewed) = (Set(named.compactMap(number)), Set(named.filter { number($0) == nil }))
            copyright = Editions.copyright.matches(in: text).compactMap { $0[1]!.asNumber }.max() ?? 0
            version = arxiv.search(text)?[1] ?? []
        }
    }

    private struct Text {
        /// Its words as numbers, of the pages with enough of them, in order.
        let source: String, lastPage: Int64, pages: [(page: Int64, words: [Int32])], imprint: Imprint
    }

    /// How the pages of two files answer to one another, each from 0 to 1.
    private struct Likeness {
        /// The pages of the file with fewer that are in the other, and of the other.
        var shorter = 0.0, longer = 0.0
        /// Shared by half of the matched pages or more, and by all but the worst fifth.
        var words = 0.0, worst = 0.0
        var step = 0.0
        /// Of the words of the shorter page, by half of the matched pages or more.
        var held = 0.0
    }

    private let db: Database
    private var texts: [Int64: Text] = [:], lately: [Int64] = [], verdicts: [BookSketch.Pair: Verdict] = [:]
    private var numbers: [Letters: Int32] = [:]

    init(_ db: Database) { self.db = db }

    func judge(_ a: Int64, _ b: Int64) throws -> Verdict {
        let pair = BookSketch.Pair(a: min(a, b), b: max(a, b))
        if let known = verdicts[pair] { return known }
        let verdict = Self.compare(try text(pair.a), try text(pair.b))
        verdicts[pair] = verdict
        return verdict
    }

    // MARK: Reading

    private func text(_ book: Int64) throws -> Text {
        lately.removeAll { $0 == book }
        lately.append(book)
        if let known = texts[book] { return known }
        if lately.count > Self.kept { texts[lately.removeFirst()] = nil }
        let text = try read(book)
        texts[book] = text
        return text
    }

    private func read(_ book: Int64) throws -> Text {
        let ids = IndexSchema.pages(of: book)
        let rows = try db.run("SELECT src, page, z FROM pages WHERE id BETWEEN ? AND ? AND src != 'md' ORDER BY id", [.integer(ids.lowerBound), .integer(ids.upperBound)])
        // A chapter is not held against a page: only what comes from one kind of file.
        let source = rows.compactMap { $0[0].string }.tally.largest?.key ?? ""
        var texts = Ordered<Int64, Letters>()
        for row in rows where row[0].string == source { texts[row[1].integer ?? 0, default: []] = try IndexedText.letters(row[2]) }
        let pages = texts.pairs.compactMap { page, text in
            let words = Self.word.all(in: text.lowered).filter { $0.count >= Self.minLetters }
            return words.count >= Self.minWords ? (page: page, words: words.map(number)) : nil
        }
        let ends = texts.values.prefix(Self.front) + texts.values.dropFirst(Self.front).suffix(Self.back)
        let imprint = Imprint(isbns: try ISBN.ofBook(book, db), Letters(ends.joined(separator: ["\n"])))
        return Text(source: source, lastPage: texts.keys.max() ?? 0, pages: pages, imprint: imprint)
    }

    private func number(_ word: Letters) -> Int32 {
        if let known = numbers[word] { return known }
        let new = Int32(numbers.count)
        numbers[word] = new
        return new
    }

    // MARK: Pages against pages

    private struct Run: Hashable { let a: Int32, b: Int32, c: Int32 }

    private static func runs(_ words: [Int32]) -> [Run] { (0...(words.count - runLength)).map { Run(a: words[$0], b: words[$0 + 1], c: words[$0 + 2]) }.distinct }

    /// For each page of a, the page of b that shares most with it, by their places in the two files.
    private static func answering(_ a: Text, _ b: Text) -> [(Int, Int)] {
        var places: [Run: [Int]] = [:]
        for (n, page) in b.pages.enumerated() { for run in runs(page.words) { places[run, default: []].append(n) } }
        return a.pages.enumerated().compactMap { n, page in
            let found = runs(page.words).compactMap { places[$0] }.filter { $0.count <= mostPlaces }
            guard let best = found.joined().tally.best, best.value >= minRuns else { return nil }
            return (n, best.key)
        }
    }

    private static func shared(_ a: [Int32], _ b: [Int32]) -> Int {
        var left = Dictionary(a.map { ($0, 1) }, uniquingKeysWith: +), shared = 0
        for word in b { if let count = left[word], count > 0 { left[word] = count - 1; shared += 1 } }
        return shared
    }

    private static func likeness(_ a: Text, _ b: Text) -> Likeness {
        let (a, b) = a.pages.count > b.pages.count ? (b, a) : (a, b)
        let pairs = answering(a, b)
        guard pairs.count >= 2 else { return Likeness() }
        let ordered = pairs.sorted { a.pages[$0.0].page < a.pages[$1.0].page }
        let counted = ordered.map { p, q in
            let one = a.pages[p].words, other = b.pages[q].words
            return (shared: Double(shared(one, other)), short: Double(min(one.count, other.count)), long: Double(max(one.count, other.count)))
        }
        let words = counted.map { $0.shared / $0.long }
        let steps = zip(ordered, ordered.dropFirst()).compactMap { one, next -> Bool? in
            let step = a.pages[next.0].page - a.pages[one.0].page
            return step <= near ? step == b.pages[next.1].page - b.pages[one.1].page : nil
        }
        return Likeness(shorter: Double(pairs.count) / Double(a.pages.count), longer: Double(Set(pairs.map(\.1)).count) / Double(b.pages.count),
                        words: PythonMath.median(words), worst: PythonMath.firstQuantile(words, of: 5), step: Double(steps.count { $0 }) / Double(max(1, steps.count)),
                        held: PythonMath.median(counted.map { $0.shared / $0.short }))
    }

    // MARK: The verdict

    /// Each names an edition by number, and none that the other names.
    private static func numbersDiffer(_ a: Imprint, _ b: Imprint) -> Bool {
        !a.numbered.isEmpty && !b.numbered.isEmpty && a.numbered.isDisjoint(with: b.numbered) || !a.version.isEmpty && !b.version.isEmpty && a.version != b.version
    }

    private static func pagesAgree(_ a: Text, _ b: Text, _ like: Likeness) -> Bool {
        let spare = max(sparePages, spareShare * Double(max(a.lastPage, b.lastPage)))
        return min(a.pages.count, b.pages.count) >= fewestPages && Double(abs(a.lastPage - b.lastPage)) <= spare && min(like.shorter, like.longer) >= whole
            && like.words >= sameWords && like.worst >= worstWords && like.step >= inStep
    }

    private static func pagesDiffer(_ a: Text, _ b: Text, _ like: Likeness) -> Bool {
        guard min(a.pages.count, b.pages.count) >= enoughPages else { return false }
        return like.shorter < fewInCommon || like.words < otherWords && like.step < outOfStep && like.held < reflowed
    }

    private static func compare(_ a: Text, _ b: Text) -> Verdict {
        if numbersDiffer(a.imprint, b.imprint) { return .edition }
        if a.source != b.source { return .unsure }
        let like = likeness(a, b)
        // What one imprint has and the other lacks is a doubt too: a reprint names the edition it was made from. One
        // edition has one ISBN in print and another as an e-book: with the same pages it proves nothing.
        if pagesAgree(a, b, like) { return a.imprint == b.imprint ? .copy : .unsure }
        let hasOtherISBN = !a.imprint.isbns.isEmpty && !b.imprint.isbns.isEmpty && a.imprint.isbns.isDisjoint(with: b.imprint.isbns)
        return hasOtherISBN || pagesDiffer(a, b, like) ? .edition : .unsure
    }
}

private extension Ordered where Key == Int, Value == Int {
    /// The page with the most runs. Of equal ones Python takes whichever its sets happen to give first; here the first.
    var best: (key: Int, value: Int)? { byValue.first.map { top in (pairs.filter { $0.1 == top.value }.map(\.0).min() ?? top.key, top.value) } }
}

extension Letters {
    /// int(), of digits only.
    var asNumber: Int? {
        guard !isEmpty else { return nil }
        return reduce(0 as Int?) { number, digit in
            guard let number, digit.traits.contains(.decimal), let value = digit.properties.numericValue, number < Int.max / 100 else { return nil }
            return number * 10 + Int(value)
        }
    }
}
