/// Every title that the library's books cite, each as its citations (cited_titles and cited_books of Engine/report.py).
struct CitedTitles {
    typealias Group = [(book: Int64, citation: Citation)]

    /// Bibliographies that must agree on a title.
    private static let firstFoundBy = 2
    private static let initial = Pattern(#"(?<!\w)[^\W\d_]\.|\s[^\W\d_]$"#), surname = Pattern(#"^[^,]*, ?"#), name = Pattern(#"[^\W\d_]+"#)

    private let groups: [Group]

    init(_ books: [ShelfBook], _ cited: [(book: Int64, rows: ReportScan.Cited)], _ copies: BookGroups) {
        let cities = Citation.cities(in: cited.map { ($0.book, $0.rows) })
        let titleWords = books.flatMap { Set($0.titleWords) }.tally, names = Set(books.flatMap { TitleWords.of($0.author) })
        var printers: [Letters: Set<Int64>] = [:]
        for (book, rows) in cited { for row in rows { printers[TitleWords.folded(row.citation.publisher), default: []].insert(book) } }
        var groups = Ordered<[Letters], Group>()
        for (book, rows) in cited {
            for citation in rows.map(\.citation) where cities.contains(citation.city) {
                let isPublisher = (printers[TitleWords.folded(citation.title)]?.count ?? 0) >= Self.firstFoundBy
                guard !isPublisher, Self.isPerson(citation, titleWords, names) else { continue }
                let begins = TitleWords.of(TitleWords.main(citation.title)).prefix(2).joined(separator: [" "])
                groups[[citation.surname, Letters(begins)], default: []].append((copies.of(book), citation))
            }
        }
        self.groups = groups.values
    }

    /// Not the end of a title taken for a name: "Painter, Designer" is made of the words of titles.
    private static func isPerson(_ citation: Citation, _ titleWords: Ordered<Letters, Int>, _ names: Set<Letters>) -> Bool {
        if initial.isIn(citation.author) { return true }
        let given = citation.author.contains(",") ? surname.replacing(in: citation.author, with: "") : citation.author
        guard let first = name.search(given)?[0].map(TitleWords.folded), !first.isEmpty, !TitleWords.common.contains(first) else { return false }
        return names.contains(first) || titleWords[citation.surname, default: 0] < 2 && titleWords[first] == nil
    }

    /// The titles that the bibliographies of several books agree on.
    var agreedOn: [Group] { groups.filter { Set($0.map(\.book)).count >= Self.firstFoundBy } }

    /// The library's own books that other books of it cite, with the publisher and year those give. One citation is
    /// enough: that the library holds that very title confirms it. Copies are one book, named by the first of them.
    func owned(by shelf: Bookshelf, _ copies: BookGroups) -> [JSONValue] {
        var found: [Int64: (by: Set<Int64>, citations: [Citation])] = [:]
        for group in groups {
            // Titles are gathered by author and first words, so one group can hold several works.
            var works = Ordered<[Letters], Group>()
            for cited in group { works[TitleWords.of(cited.citation.title), default: []].append(cited) }
            for same in works.values {
                guard let book = shelf.theOne(same[0].citation.surname, same[0].citation.title, copies) else { continue }
                let by = Set(same.map(\.book)).subtracting([book])
                if by.isEmpty { continue }
                found[book, default: ([], [])].by.formUnion(by)
                found[book]!.citations += same.map(\.citation)
            }
        }
        return found.sorted { $0.key < $1.key }.map { book, cited in
            .object(JSONObject([
                ("book", .number(book)), ("by", .array(cited.by.sorted().map { .number($0) })),
                ("publisher", .letters(cited.citations.map(\.publisher).mostCommon)), ("year", .letters(cited.citations.map(\.year).mostCommon)),
            ]))
        }
    }
}
