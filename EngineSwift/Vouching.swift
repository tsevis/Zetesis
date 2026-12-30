import Foundation

/// Which books the library's own pages name, for the app's shop window (Engine/vouch.py). A catalogue files "Dracula"
/// under photographic fiction, so its word alone is not enough to show a book to anyone: the library's books must name it,
/// title and author together, and the library must lack it. A book asked about with "taught" is on the lists of many
/// courses: it comes back with no books when none names it.
struct Vouching {
    /// Books of one question.
    private static let most = 4000
    /// Words between an author and a title of a word or two.
    private static let beside = 10
    /// Bodies that catalogues name as authors. Their last word stands beside any title in any bibliography.
    private static let bodies = Set(["academy", "association", "board", "college", "commission", "committee", "company", "council", "department",
                                     "gallery", "institute", "institution", "library", "ministry", "museum", "office", "press", "school", "service",
                                     "society", "staff", "university"].map(\.letters))
    private static let afterName = Set(["jr", "sr", "ii", "iii", "iv", "phd", "md", "et", "al", "ed", "eds"].map(\.letters))

    struct NotUnderstood: LocalizedError { var errorDescription: String? { "a list of books was expected, each with its id, title and author" } }

    private struct Asked {
        let id: String, title: Letters, surname: Letters, author: Letters, isbns: [Letters], isTaught: Bool

        init(_ json: JSONValue) throws {
            guard let book = json.object, let id = book["id"]?.string, let title = book["title"]?.string, let author = book["author"]?.string else { throw NotUnderstood() }
            (self.id, self.title, self.author, surname) = (id, title.letters, author.letters, Vouching.surname(of: author.letters))
            isbns = (book["isbns"]?.array ?? []).compactMap { $0.string?.letters }
            isTaught = book["taught"]?.bool ?? false
        }

        /// The same for every entry a catalogue has of one book.
        var work: Work { Work(surname: surname, stems: Set(TitleWords.stems(Bookshelf.bare(title)))) }
    }

    private struct Work: Hashable { let surname: Letters, stems: Set<Letters> }

    /// "Albers, Anni" and "Anni Albers" are both of Albers.
    static func surname(of author: Letters) -> Letters {
        let name = TitleWords.of(Letters(author.prefix { $0 != "," })).filter { !afterName.contains($0) && !$0.allSatisfy { [.decimal, .digit].contains($0.properties.numericType) } }
        return bodies.isDisjoint(with: name) ? name.last ?? [] : []
    }

    /// Answers the question of the app; nil before there is an index.
    static func answer(_ input: Data, home: EngineHome) throws -> Data? {
        guard let books = try JSONReader.read(input).array else { throw NotUnderstood() }
        let asked = try books.map(Asked.init)
        guard let path = try IndexFile.current(home: home) else { return nil }
        let (copies, isbns) = try lastReport(home)
        return JSONWriter.write(.array(try vouched(try Database(path), Array(asked.prefix(most)), copies, isbns)))
    }

    /// The groups of copies and the ISBNs that the last report found; none before there is one.
    private static func lastReport(_ home: EngineHome) throws -> (BookGroups, Set<String>) {
        guard home.report.exists else { return (BookGroups(), []) }
        let known = try JSONReader.read(home.report.contents()).object ?? JSONObject()
        var groups = BookGroups()
        for group in known["duplicates"]?.array ?? [] {
            let books = (group.object?["books"]?.array ?? []).compactMap(\.integer)
            for book in books.dropFirst() { groups.join(books[0], book) }
        }
        return (groups, Set(known["isbns"]?.strings ?? []))
    }

    /// Without the books the library has, by title and author, by ISBN or by the number of the scan, in any entry of theirs.
    private static func lacking(_ books: [Asked], _ own: [ShelfBook], _ isbns: Set<String>) -> [Asked] {
        let shelf = Bookshelf(own), ownership = Ownership(own)
        let has = Set(books.filter { book in
            book.isbns.contains { ISBN.full($0).map(isbns.contains) ?? false } || shelf.has(book.surname, book.title)
                || ownership.has(book.title, by: book.surname, number: book.id.letters)
        }.map(\.work))
        return books.filter { !has.contains($0.work) }
    }

    private static func vouched(_ db: Database, _ asked: [Asked], _ copies: BookGroups, _ isbns: Set<String>) throws -> [JSONValue] {
        let books = asked.filter { !$0.surname.isEmpty && !TitleWords.of(TitleWords.main($0.title)).isEmpty }, mentions = Mentions(db: db)
        return try lacking(books, ShelfBook.all(db), isbns).compactMap { book in
            guard let phrase = Mentions.phrase(of: Bookshelf.whole(book.title), by: book.author) else { return nil }
            let words = TitleWords.of(phrase).count, isShort = words <= Bookshelf.shortTitle
            if words == 0 { return nil }
            let found = try autoreleasepool { try mentions.of(phrase, by: book.surname, near: isShort ? beside : Mentions.near, isStrict: isShort) }
            let named = Mentions.oncePerCopy(found, copies)
            guard !named.isEmpty || book.isTaught else { return nil }
            return .object(JSONObject([("id", .string(book.id)), ("count", .number(named.count)), ("books", .array(named))]))
        }
    }
}
