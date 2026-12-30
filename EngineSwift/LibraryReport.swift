import Foundation

/// What the library lacks and what it has twice, for the app's "My Library" (Engine/report.py). A cited title is counted
/// again through the index: the bibliographies of several books find it, and every book that names it near its author
/// counts. Copies of one book count once. Nothing is written into the library.
struct LibraryReport {
    /// Raise the first when books must be read again (ReportScan), the second when only the report must be made again.
    private static let version: Int64 = 2, reportVersion: Int64 = 8
    /// How many books must cite a title before it is reported: fewer in a small library.
    private static let minBooks = 5, minBooksSmall = 3, smallLibrary = 500
    /// One title under two authors is one book when they share this much of their pages.
    private static let samePages = 0.5
    /// What is left of a title cut at its number: "der Kunst des 12. Jahrhunderts".
    private static let century = Pattern(#"(?:jahrhunderts?|siecles?|century|centuries|secolo|siglo)$"#)

    let home: EngineHome

    /// Writes the report when the library changed since the last one; true if it did.
    func make() throws -> Bool {
        guard let path = try IndexFile.current(home: home) else { return false }
        let db = try Database(path), books = try ShelfBook.all(db)
        let stamp = ShelfBook.stamp(of: books, versions: [Self.version, Self.reportVersion])
        if let last = try? JSONReader.read(home.report.contents()).object, last["stamp"]?.string == stamp { return false }
        let read = try ReportScan(books, index: path, home: home), editions = Editions(db)
        let duplicates = try Duplicates(books, read.sketches, home: home, judge: editions.judge)
        let titles = CitedTitles(books, read.cited, duplicates.groups), shelf = Bookshelf(books)
        let result = JSONObject([
            ("version", .number(Self.version)), ("stamp", .string(stamp)), ("made", .double(secondsNow())),
            ("missing", .array(try missing(db, shelf, titles, duplicates.groups))), ("cited", .array(titles.owned(by: shelf, duplicates.groups))),
            ("duplicates", .array(duplicates.found.map { group in
                .object(JSONObject([("kind", .string(group.kind.rawValue)), ("books", .array(group.books.map { .number($0) }))]))
            })),
            ("isbns", .strings(try ISBN.ofBooks(books.map(\.id), db))),
        ])
        try SafeWrite.write(JSONWriter.write(.object(result)), to: home.report)
        return true
    }

    // MARK: What is missing

    private struct Missing {
        let surname: Letters, title: Letters, json: JSONObject
        /// The library's books that name it, and those whose bibliographies found it.
        let count: Int, cited: Int, pages: Set<Int64>

        /// One author, and every word of one title in the other: "Meggs' History of Graphic Design".
        func isSameWork(_ other: Missing) -> Bool {
            guard surname == other.surname else { return false }
            let names: Set = [surname, TitleWords.stem(surname)]
            let one = Set(TitleWords.stems(title)).subtracting(names), its = Set(TitleWords.stems(other.title)).subtracting(names)
            return min(one.count, its.count) >= 2 && (one.isSubset(of: its) || its.isSubset(of: one))
        }
    }

    /// The titles most of the library's books cite and the library does not have, most cited first.
    private func missing(_ db: Database, _ shelf: Bookshelf, _ titles: CitedTitles, _ copies: BookGroups) throws -> [JSONValue] {
        let enough = shelf.books.count >= Self.smallLibrary ? Self.minBooks : Self.minBooksSmall
        let ownership = Ownership(shelf.books), mentions = Mentions(db: db)
        let found = try titles.agreedOn.compactMap { group in
            try autoreleasepool { try Self.missing(group, enough, shelf, ownership, mentions, copies) }
        }
        return Self.oneEntryPerBook(found).map { .object($0.json) }
    }

    private static func missing(_ group: CitedTitles.Group, _ enough: Int, _ shelf: Bookshelf, _ ownership: Ownership, _ mentions: Mentions,
                                _ copies: BookGroups) throws -> Missing? {
        func most(_ part: KeyPath<Citation, Letters>) -> Letters { group.map { $0.citation[keyPath: part] }.mostCommon }
        let surname = group[0].citation.surname, title = most(\.title), author = most(\.author)
        guard !shelf.has(surname, title), !ownership.has(title, by: surname), let phrase = Mentions.phrase(of: title, by: author),
              !century.begins(TitleWords.folded(phrase)) else { return nil }
        let found = try mentions.of(phrase, by: surname), named = Mentions.oncePerCopy(found, copies)
        guard named.count >= enough else { return nil }
        let id = surname + ["|"] + TitleWords.of(TitleWords.main(title)).joined(separator: [" "])
        let json = JSONObject([
            ("id", .letters(id)), ("title", .letters(title)), ("author", .letters(author)), ("place", .letters(most(\.place))),
            ("publisher", .letters(most(\.publisher))), ("year", .letters(most(\.year))), ("count", .number(named.count)), ("books", .array(named)),
        ])
        return Missing(surname: surname, title: title, json: json, count: named.count, cited: Set(group.map(\.book)).count, pages: Set(found.values.flatMap(\.pages)))
    }

    /// Drops a title that a surer entry already has, also under another author ("The End of Print").
    private static func oneEntryPerBook(_ titles: [Missing]) -> [Missing] {
        let surest = titles.enumerated().sorted { ($1.element.count, $1.element.cited, $0.offset) < ($0.element.count, $0.element.cited, $1.offset) }.map(\.element)
        func name(_ title: Missing) -> [Letters] { TitleWords.of(TitleWords.main(title.title)) }
        return surest.reduce(into: []) { kept, title in
            let isTwin = kept.contains { other in
                name(other) == name(title) && Double(other.pages.intersection(title.pages).count) >= samePages * Double(min(other.pages.count, title.pages.count))
            }
            if !isTwin, !kept.contains(where: { $0.isSameWork(title) }) { kept.append(title) }
        }
    }
}
