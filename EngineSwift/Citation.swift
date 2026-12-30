/// A book that a page of text cites, read from its notes and bibliography (Engine/citations.py): it is found by its
/// cheapest sure sign, "City: Publisher, year" (or "City year"), and only the text just before it is searched for a title
/// and an author.
struct Citation {
    /// Folded, its words as the index holds them: "o brien".
    let surname: Letters
    let author: Letters, title: Letters, place: Letters, publisher: Letters, year: Letters

    static let year = #"(?:1[5-9]\d\d|20[0-2]\d)"#
    private static let upper = "A-ZÀ-ÖØ-ÞΑ-ΩΆΈΉΊΌΎΏА-Я"
    /// Characters before the place that can hold the author and the title.
    private static let window = 260, maxPage = 20_000
    /// A page with fewer years on it is not a list of citations.
    private static let minYears = 2
    private static let minTitle = 6, maxTitle = 180, minName = 3
    /// A place not among the known ones counts once so many books print it.
    private static let placeBooks = 4

    /// Where most books are published.
    private static let places = [
        "London", "New York", "Oxford", "Cambridge", "Paris", "Berlin", "Munich", "München", "Leipzig", "Vienna", "Wien", "Rome", "Roma", "Milan",
        "Milano", "Florence", "Firenze", "Princeton", "Chicago", "Venice", "Venezia", "Torino", "Stuttgart", "Leiden", "Amsterdam", "Athens", "Αθήνα",
        "Αθήναι", "Θεσσαλονίκη", "Boston", "Mainz", "Darmstadt", "Köln", "Cologne", "Frankfurt", "Basel", "Zürich", "Zurich", "Washington",
        "Philadelphia", "Berkeley", "New Haven", "Edinburgh", "Bologna", "Napoli", "Madrid", "Barcelona", "Brussels", "Bruxelles", "Istanbul",
        "Tübingen", "Göttingen", "Hamburg", "Cambridge, MA", "Cambridge, Mass.", "New Haven, CT", "Cheshire, CT", "Harmondsworth", "Toronto",
        "Princeton, NJ", "Minneapolis", "Los Angeles", "San Francisco", "London and New York", "New York and London", "Москва", "Київ",
    ].map(\.letters)
    private static let placeSet = Set(places), placeWords = Set(places.flatMap(TitleWords.of))

    /// The names as one pattern, the longest first: a shorter one may be the beginning of it.
    private static func anyOf(_ names: [Letters]) -> String { names.sorted { $0.count > $1.count }.map(Pattern.escaped).joined(separator: "|") }

    private static let anchors = {
        let word = "[\(upper)][\\w.'’\\-]{1,14}", place = "\(word)(?:(?:,| and| &|/)? \(word)){0,3}"
        return [Pattern("(?<![\\w.'’\\-])(\(place)): ([\(upper)][^():;.\\d]{1,45}),? \\(?(\(year))"),
                Pattern("(?<=[.)\\]] )(\(place)): ([\(upper)][^():;.\\d]{2,45})\\.()"),
                Pattern("(?<=[,(.] )(\(anyOf(places.filter { !$0.contains(",") })))(),? (\(year))")]
    }()
    private static let name = "[\(upper)][\\w'’\\-]+", initials = "(?:[\(upper)]\\.[ \\-]?){1,4}"
    /// "Tufte, Edward R. " and "Tufte, E. R. (1983) "
    private static let inverted = Pattern("(?<!\\w)((?:(?:van|von|de|du) )?\(name)), ((?:\(name)|\(initials))[^:()\\d“\"‘]{0,60}?)"
        + "(?:\\.|, eds?\\.|\\(eds?\\.\\))?,? ?(?:[.,] ?|\\()(?:(\\d{4})[a-z]?\\)?[.,:]? )?(?=[\(upper)\\d])")
    /// "Edward R. Tufte, ". A name is a whole word: a run of capitals can be cut into names in more ways than can be tried.
    private static let wholeName = "\(name)(?![\\w'’\\-])"
    private static let direct = Pattern("(?<!\\w)((?:\(wholeName)|\(initials))(?: ?(?:\(wholeName)|\(initials)|van|von|de|and|&)){1,5}), (?=[\(upper)\\d])")
    private static let notAPerson = Pattern(#"Press|University|Museum|Books|Publish|Sons\b|York|London|\bIn\b|\bSee\b"#)
    /// The end of another citation inside what should be one title.
    private static let another = Pattern(#"\d{4}\)|\d{4}\. |[a-z]{3,}\. [A-Z]"#)
    /// What follows is a chapter, an article or a leftover, not a book.
    private static let notABook = Pattern(#"(?:In|Ibid|See|Trans|Vol|eds?|Unpub|Journal|Proceedings|Proc|Transactions)\b|\d+(?:st|nd|rd|th) ed|\d+ vols|\w+;|["#
        + upper + #"]\.|.*(?:Press|Publish\w*)$|\W"#)
    private static let inABook = Pattern(#"[”"’],? [iI]n |\bin [A-Z][\w. ]+ \(?eds?\b|\bIn:? "#)
    private static let years = Pattern(year)
    private static let nextPublisher = Pattern(",? \\(?(?:\(anyOf(places)))(?::|,? \(year)).*$|, \(year)\\b.*$")
    private static let and = Pattern(" and | & "), swallowed = Pattern(#"\w{3,}\.\s"#), noCity = Pattern(#"\d|Vol|Press|University"#)

    /// Up to where another edition's place or year begins.
    private static func clean(_ title: Letters) -> Letters { nextPublisher.replacing(in: title, with: "").stripped(of: " .,;*“”\"‘’'") }

    private typealias Found = (surname: Letters, author: Letters, title: Letters, year: Letters)

    private static func isTitle(_ text: Letters) -> Bool { (minTitle...maxTitle).contains(text.count) && !another.isIn(text) }

    private static func direct(_ before: Letters) -> Found? {
        for match in direct.matches(in: before).reversed() {
            let title = match.after, author = match[1]!
            if !notAPerson.isIn(author), isTitle(title) {
                let first = and.split(author)[0].split { $0.traits.contains(.space) }
                return (Letters(first.last ?? []), author, title, [])
            }
        }
        return nil
    }

    private static func inverted(_ before: Letters) -> Found? {
        for match in inverted.matches(in: before) {
            let title = match.after.stripped, surname = match[1]!, given = match[2]!
            if !notAPerson.isIn(surname + given), isTitle(title) { return (surname, surname + ", ".letters + given, title, match[3] ?? []) }
        }
        return nil
    }

    private init?(before: Letters, place: Letters, publisher: Letters, year: Letters) {
        var before = before, place = place
        // The place may have swallowed the end of the title: "Computing. Cambridge" is "Cambridge".
        if let end = Self.swallowed.matches(in: place).last?.end { (before, place) = (before + place[..<end], place.cut(from: end)) }
        func trimmed(_ marks: String) -> Letters { Letters(before[..<(before.lastIndex { !marks.unicodeScalars.contains($0) }.map { $0 + 1 } ?? 0)]) }
        before = Letters(before[..<(before.lastIndex { !$0.traits.contains(.space) }.map { $0 + 1 } ?? 0)])
        let isInBrackets = before.last == "("
        before = trimmed(" (,")
        guard !trimmed(" .,").ends(with: "\"”’"), !Self.inABook.isIn(Letters(before.suffix(Self.maxTitle))),
              let found = (isInBrackets ? Self.direct(before) : nil) ?? Self.inverted(before) else { return nil }
        let title = Self.clean(found.title)
        guard !Self.notABook.begins(title), !Self.placeSet.contains(title), !title.contains("*"), !found.author.contains("*"),
              TitleWords.of(TitleWords.main(title)).joined().count >= Self.minName else { return nil }
        let parts = TitleWords.all(TitleWords.folded(found.surname))
        guard parts.joined().count >= Self.minName, !Self.placeWords.isSuperset(of: parts) else { return nil }
        self.init(surname: Letters(parts.joined(separator: [" "])), author: found.author.stripped(of: " ,"), title: title, place: place.stripped,
                  publisher: publisher.stripped(of: " ,"), year: year.isEmpty ? found.year : year)
    }

    init(surname: Letters, author: Letters, title: Letters, place: Letters, publisher: Letters, year: Letters) {
        (self.surname, self.author, self.title, self.place, self.publisher, self.year) = (surname, author, title, place, publisher, year)
    }

    /// The books cited on a page, in the order of the signs they were found by.
    static func all(in text: Letters) -> [Citation] {
        guard years.places(in: text).count >= minYears else { return [] }
        let line = Letters(TitleWords.oneLine(text).prefix(maxPage))
        var found: [Citation] = [], seen = Set<[Letters]>()
        for anchor in anchors {
            for match in anchor.matches(in: line) {
                guard let citation = Citation(before: line.cut(match.start - window, match.start), place: match[1]!, publisher: match[2]!, year: match[3]!),
                      seen.insert([citation.surname, citation.title]).inserted else { continue }
                found.append(citation)
            }
        }
        return found
    }

    /// "Vancouver" of "Vancouver, BC".
    var city: Letters { Self.city(place) }
    private static func city(_ place: Letters) -> Letters { Letters(place.prefix { $0 != "," }).stripped }

    /// The cities known, and those that several books name.
    static func cities(in cited: some Sequence<(Int64, [(page: Int64, citation: Citation)])>) -> Set<Letters> {
        var books: [Letters: Set<Int64>] = [:]
        for (book, rows) in cited { for row in rows { books[row.citation.city, default: []].insert(book) } }
        return Set(books.filter { $0.value.count >= placeBooks && !noCity.isIn($0.key) }.keys).union(places.map(city))
    }
}
