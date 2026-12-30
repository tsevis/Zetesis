import CryptoKit
import Foundation

/// Which of the library's items are papers and not books, what each one is, and which cites which, for the app's Study
/// (Engine/papers.py). A paper is known by the marks papers carry on their first pages and by the list of works at its
/// end; where the marks are few it is only "perhaps" one, and the app asks.
struct Papers {
    private static let version: Int64 = 3
    /// Papers that must cite a work before it is reported as missing, and whose lists must give a title before it counts.
    private static let minCiting = 3, firstFoundBy = 2
    /// Letters of a short title, and of the author who must stand before it, and how near.
    private static let minShort = 12, minSurname = 3, authorsWithin = 120
    /// Of the longer of two titles, one inside the other, that are one work with and without its subtitle.
    private static let same = 0.6

    let home: EngineHome

    /// Writes the papers when the library changed since the last time; true if it did.
    func make() throws -> Bool {
        guard let path = try IndexFile.current(home: home) else { return false }
        let db = try Database(path), stamp = try stamp(of: db)
        if let last = try? JSONReader.read(home.papers.contents()).object, last["stamp"]?.string == stamp { return false }
        let read = try Paper.all(db), listed = Self.works(in: read), starts = TitleStarts(listed.keys)
        let papers = read.map { Self.asOthersNameIt($0, listed, starts) }
        let titles = Set(try db.run("SELECT title FROM books").map { TitleWords.squeezed(($0[0].string ?? "").letters) } + papers.map(\.name))
        let cites = Self.citedByEach(papers), owned = titles.filter { $0.count >= WorkListed.minLetters }
        let result = JSONObject([
            ("version", .number(Self.version)), ("stamp", .string(stamp)), ("made", .double(secondsNow())),
            ("papers", .array(papers.map { $0.json(cites: cites[$0.book] ?? []) })),
            ("missing", .array(Self.missing(papers.filter(\.isSure), owned: Array(owned)))),
        ])
        try SafeWrite.write(JSONWriter.write(.object(result)), to: home.papers)
        return true
    }

    /// Changes when an item is added, removed, renamed or read again.
    private func stamp(of db: Database) throws -> String {
        let rows = try db.run("SELECT id, text_stamp, title, author, pages FROM books ORDER BY id").map { JSONValue.array($0.map(\.json)) }
        return Insecure.SHA1.hex(of: JSONWriter.inASCII(.array([.number(Self.version), .array(rows)])))
    }

    // MARK: Titles in lists

    /// The library's papers that each one's list names. Copies of one paper do not cite each other.
    private static func citedByEach(_ papers: [Paper]) -> [Int64: [Int64]] {
        let copies = Dictionary(grouping: papers, by: \.name), starts = TitleStarts(copies.keys)
        return Dictionary(uniqueKeysWithValues: papers.map { paper in
            let named = starts.names(in: paper.letters).filter { $0 != paper.name }.flatMap { copies[$0] ?? [] }
            return (paper.book, named.filter { isNamed($0, in: paper.letters) }.map(\.book).sorted())
        })
    }

    private static let authorEnd = Pattern(#"[,;&]| and "#)

    /// A list of works names the paper. A short title may be part of another, so its author must stand before it.
    private static func isNamed(_ paper: Paper, in letters: Letters) -> Bool {
        if paper.name.count >= WorkListed.minLetters { return letters.holds(paper.name) }
        let surname = TitleWords.squeezed(Letters(authorEnd.split(paper.author)[0].split(separator: " ", omittingEmptySubsequences: false).last ?? []))
        guard paper.name.count >= minShort, surname.count >= minSurname, let at = letters.firstPlace(of: paper.name) else { return false }
        return letters.cut(at - authorsWithin, at).holds(surname)
    }

    private typealias Listed = Ordered<Letters, [(by: Letters, work: WorkListed)]>

    /// Each work by its title, squeezed: the papers that list it, and what they say of it.
    private static func works(in papers: [Paper]) -> Listed {
        papers.reduce(into: Listed()) { found, paper in
            for work in WorkListed.entries(in: paper.list).compactMap(WorkListed.init) { found[TitleWords.squeezed(work.title), default: []].append((paper.name, work)) }
        }
    }

    /// The paper with the title, the year and the authors that other papers give it, where its own pages are unclear. A
    /// title others list and that stands at the top of the paper's own pages is the paper's.
    private static func asOthersNameIt(_ paper: Paper, _ listed: Listed, _ starts: TitleStarts) -> Paper {
        let tops = starts.names(in: paper.top).filter { Set(listed[$0, default: []].map(\.by)).subtracting([paper.name]).count >= firstFoundBy }
        func worth(_ name: Letters) -> (Int, Int) { (paper.name.holds(name) ? 1 : 0, name.count) }
        let name = tops.reduce(nil as Letters?) { best, name in best.map { worth(name) > worth($0) ? name : $0 } ?? name } ?? paper.name
        let given = listed[name, default: []].filter { $0.by != paper.name }.map(\.work)
        guard !given.isEmpty else { return paper }
        var paper = paper
        let year = paper.isDated ? [] : given.map(\.year).mostCommon
        if !paper.name.holds(name) { paper.title = given.map(\.title).mostCommon }
        if !year.isEmpty { paper.year = year }
        paper.author = PaperFacts.fuller(paper.author, PaperFacts.inOrder(given.map(\.author).mostCommon))
        return paper
    }

    // MARK: What is missing

    /// The works several papers list and the library does not have, most listed first.
    private static func missing(_ papers: [Paper], owned: [Letters]) -> [JSONValue] {
        let found = works(in: papers).pairs.filter { name, group in
            Set(group.map(\.by)).count >= firstFoundBy && !owned.contains { $0.holds(name) || isSame(name, $0) }
        }
        let starts = TitleStarts(found.map(\.0))
        var citing: [Letters: [Letters: Int64]] = [:]
        for paper in papers { for name in starts.names(in: paper.letters) { citing[name, default: [:]][paper.name] = paper.book } }
        let works = found.compactMap { name, group in
            citing[name].flatMap { $0.count >= minCiting ? (name: name, works: group.map(\.work), by: $0.values.sorted()) : nil }
        }.sorted { ($1.by.count, $0.name) < ($0.by.count, $1.name) }
        // Without a title that is most of one already listed, or the other way round.
        var kept: [Letters] = []
        return works.compactMap { name, works, by in
            if kept.contains(where: { isSame(name, $0) }) { return nil }
            kept.append(name)
            return .object(JSONObject([("id", .letters(name)), ("title", .letters(works.map(\.title).mostCommon)), ("author", .letters(works.map(\.author).mostCommon)),
                                       ("year", .letters(works.map(\.year).mostCommon)), ("by", .array(by.map { .number($0) }))]))
        }
    }

    /// One title is most of the other: it was written without its subtitle, or cut.
    private static func isSame(_ one: Letters, _ other: Letters) -> Bool {
        let (short, long) = one.count <= other.count ? (one, other) : (other, one)
        return Double(short.count) >= same * Double(long.count) && long.holds(short)
    }
}

/// Titles by their first letters, so that a list is read once for all of them.
struct TitleStarts {
    private static let length = 12, base: UInt64 = 0x100000001B3
    /// By a sum of the first letters that is moved on from letter to letter; two may share one, and are told apart after.
    private var titles: [UInt64: [Letters]] = [:]

    init(_ names: some Sequence<Letters>) {
        for name in names where name.count >= Self.length { titles[Self.sum(name.prefix(Self.length)), default: []].append(name) }
    }

    private static func sum(_ letters: ArraySlice<Unicode.Scalar>) -> UInt64 { letters.reduce(0) { $0 &* base &+ UInt64($1.value) } }

    /// The titles that stand in a list of works, in order.
    func names(in letters: Letters) -> [Letters] {
        guard letters.count >= Self.length, !titles.isEmpty else { return [] }
        let leaving = (1..<Self.length).reduce(1 as UInt64) { power, _ in power &* Self.base }
        var sum = Self.sum(letters.prefix(Self.length)), here = Set<UInt64>()
        if titles[sum] != nil { here.insert(sum) }
        for n in Self.length..<max(letters.count, Self.length) {
            sum = (sum &- UInt64(letters[n - Self.length].value) &* leaving) &* Self.base &+ UInt64(letters[n].value)
            if titles[sum] != nil { here.insert(sum) }
        }
        return here.flatMap { titles[$0] ?? [] }.filter(letters.holds).sorted()
    }
}

/// An item of the library read as a paper.
struct Paper {
    let book: Int64, isSure: Bool
    fileprivate(set) var title: Letters, author: Letters, year: Letters
    let doi: Letters, arxiv: Letters
    /// The text of its list of works, and the same squeezed.
    let list: Letters, letters: Letters
    let abstract: Letters
    /// The letters among which its title is.
    let top: Letters
    /// Its number or its file tells its year.
    let isDated: Bool
    /// Its first page, after what an archive put before it.
    let front: Int

    var name: Letters { TitleWords.squeezed(title) }

    /// A longer item is a book, or a thesis, which is read like one.
    private static let maxPages: Int64 = 120
    /// Rows of the index that hold the marks of a paper.
    private static let headPages = 3, tailPages = 6
    private static let sure = 3, perhaps = 1
    /// Pages; a longer item without an abstract or a number may be a magazine or a catalogue.
    private static let short: Int64 = 40

    private static let doiSign = Pattern(#"\b10\.\d{4,9}/[^\s\"<>)\]]+"#), arxivSign = Pattern(#"(?i)arxiv:\s*(\d{4}\.\d{4,5}|[a-z-]+/\d{7})"#)
    private static let arxivName = Pattern(#"^(\d{4}\.\d{4,5})(?:v\d+)?$"#)
    private static let abstractSign = Pattern(#"(?im)^[^\w\n]*(?:abstract|a\s?b\s?s\s?t\s?r\s?a\s?c\s?t|résumé|zusammenfassung|περίληψη|resumen)\b"#)
    /// What an archive puts before the first page, and only on such a page.
    private static let cover = Pattern(#"(?i)jstor|researchgate|citation for published|sci-hub"#), profile = Pattern(#"(?i)see profile|see discussions, stats"#)
    /// The library has no better title than a file's name, or a number.
    private static let fileTitle = Pattern(#"_|^\S*\d\S*$"#)
    private static let periodical = Pattern(#"(?i)\b(?:proceedings|journal of|transactions on|vol\.\s*\d+|issn|conference|siggraph|university|department of|eurographics)\b"#)
    private static let isbn = Pattern(#"(?i)\bISBN"#)
    /// Of a list of files or works that somebody wrote.
    private static let table = "|---|".letters

    static func all(_ db: Database) throws -> [Paper] {
        try db.run("SELECT id, key, title, author, pages FROM books WHERE pages <= ? ORDER BY id", [.integer(maxPages)]).compactMap { row in
            try autoreleasepool { try Paper(row, db) }
        }
    }

    /// How much an item looks like a paper.
    private static func marks(_ head: Letters, _ tail: Letters, isNamedAsOne: Bool, pages: Int64) -> Int {
        let hasID = isNamedAsOne || doiSign.isIn(head) || arxivSign.isIn(head), hasAbstract = abstractSign.isIn(head)
        let found = (hasAbstract ? 2 : 0) + (hasID ? 2 : 0) + (periodical.isIn(head) ? 1 : 0) + (WorkListed.heading.isIn(tail) ? 2 : 0) - (isbn.isIn(head) ? 3 : 0)
        return hasID || hasAbstract || pages <= short ? found : min(found, perhaps)
    }

    /// Nil when it is a book, or has no text to tell by.
    private init?(_ row: [DatabaseValue], _ db: Database) throws {
        guard let book = row[0].integer, let key = row[1].string else { return nil }
        let ids = IndexSchema.pages(of: book), pages = row[4].integer ?? 0
        let texts = try db.run("SELECT z FROM pages WHERE id BETWEEN ? AND ? ORDER BY id", [.integer(ids.lowerBound), .integer(ids.upperBound)]).map { try IndexedText.letters($0[0]) }
        func joined(_ some: ArraySlice<Letters>) -> Letters { Letters(some.joined(separator: ["\n"])) }
        let head = joined(texts.prefix(Self.headPages)), tail = joined(texts.suffix(Self.tailPages))
        let file = Letters(key.letters.split(separator: "/", omittingEmptySubsequences: false).last ?? [])
        let named = Self.arxivName.match(file), score = Self.marks(head, tail, isNamedAsOne: named != nil, pages: pages)
        guard !head.stripped.isEmpty, score >= Self.perhaps, !texts[0].filter({ $0 != " " }).holds(Self.table) else { return nil }
        let whole = joined(texts[...]), first = texts.count > 1 && Self.isCover(texts[0], before: texts[1]) ? 2 : 1
        // The title and the authors are clearer on the page of an archive that names them.
        let page = texts[first - 1], front = Self.profile.isIn(texts[0]) && !Self.abstractSign.isIn(page) ? texts[0] : page
        let own = Self.head(title: (row[2].string ?? "").letters, file: file, front: front, whole: whole)
        let given = (row[3].string ?? "").letters, number = (named ?? Self.arxivSign.search(head))?[1] ?? []
        let dated = PaperFacts.yearNamed(file: file, arxiv: number)
        (self.book, isSure, title, arxiv, self.front) = (book, score >= Self.sure, own.title, number, first)
        author = !given.isEmpty && PaperFacts.isNamed(given, on: head) ? given : own.authors
        list = WorkListed.list(in: whole)
        letters = TitleWords.squeezed(list)
        year = dated.isEmpty ? PaperFacts.yearPrinted(front, list: list) : dated
        let doi = Self.doiSign.search(head)?[0] ?? []
        self.doi = Letters(doi[..<(doi.lastIndex { !".,;".unicodeScalars.contains($0) }.map { $0 + 1 } ?? 0)])
        (abstract, top, isDated) = (PaperFacts.abstract(of: page), PaperFacts.top(of: front), !dated.isEmpty)
    }

    /// The page is an archive's, and the paper begins after it.
    private static func isCover(_ page: Letters, before next: Letters) -> Bool { cover.isIn(page) && (profile.isIn(page) || abstractSign.isIn(next)) }

    /// The title the library has, unless a program wrote it: then it is not on the page and the file's own is.
    private static func head(title: Letters, file: Letters, front: Letters, whole: Letters) -> (title: Letters, authors: Letters) {
        let isOne = !title.isEmpty && !PaperTitle.noTitle.isIn(title), page = TitleWords.squeezed(front), plain = TitleWords.squeezed(title)
        let isFile = !isOne || plain == TitleWords.squeezed(file) || fileTitle.isIn(title)
        let own = PaperTitle.head(of: isOne ? title : file, firstPage: front, text: whole, isFile: isFile)
        if !isOne || page.holds(plain) { return own }
        let other = PaperTitle.head(of: file, firstPage: front, text: whole)
        return page.holds(TitleWords.squeezed(other.title)) ? other : own
    }

    func json(cites: [Int64]) -> JSONValue {
        .object(JSONObject([
            ("book", .number(book)), ("sure", .bool(isSure)), ("title", .letters(title)), ("author", .letters(author)), ("year", .letters(year)),
            ("doi", .letters(doi)), ("arxiv", .letters(arxiv)), ("about", .letters(abstract)), ("front", .number(front)),
            ("cites", .array(cites.map { .number($0) })),
        ]))
    }
}
