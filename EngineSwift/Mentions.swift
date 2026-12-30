/// The pages of the library that name a title near its author, found through the index (mentions and passage of
/// Engine/report.py).
struct Mentions {
    struct Mention { let page: Int64, number: DatabaseValue, passage: String }

    /// The pages of each book: the first of them told, the others only counted.
    typealias Found = Ordered<Int64, (first: Mention, pages: [Int64])>

    /// Words between an author and a title that belong together.
    static let near = 25
    /// Letters between an author and a title of theirs: other names, a year.
    private static let byAuthor = 60, quote = "[\"“”‘’'*_«»]*"
    /// Characters after a short title in which its year must come, and of a passage on each side of the title.
    private static let citedWithin = 120, around = 90, maxPhrase = 8
    /// Markdown's own signs: emphasis, headings, and the address of a link.
    private static let markdown = Pattern(#"\*+|(?<!\S)#+ |(?<=\])\([^()\s]*\)"#), year = Pattern(Citation.year)

    let db: Database

    /// What to look for in the texts: the title without its subtitle. A title of its own author's name says too little: it
    /// is looked for whole, and without a subtitle it cannot be told from the name.
    static func phrase(of title: Letters, by author: Letters) -> Letters? {
        let main = TitleWords.main(title), words = TitleWords.of(main)
        if !Set(words).isSubset(of: TitleWords.of(author)) { return main }
        return TitleWords.of(title).count > words.count ? title : nil
    }

    /// The pages that name the phrase near the surname, or right after it, as a title of theirs.
    func of(_ phrase: Letters, by surname: Letters, near: Int = near, isStrict: Bool = false) throws -> Found {
        let searched = TitleWords.all(TitleWords.folded(phrase)).prefix(Self.maxPhrase).map(\.string).joined(separator: " ")
        let query = "NEAR(\"\(surname.string)\" \"\(searched)\", \(near))"
        // Markdown last: it numbers its pages in its own way, and the page is opened in the PDF.
        let rows = try db.run("SELECT rowid FROM pages_fts WHERE pages_fts MATCH ?", [.string(query)]).compactMap { row -> (isMarkdown: Int, id: Int64)? in
            guard let id = row[0].integer, let source = try db.run("SELECT src FROM pages WHERE id = ?", [.integer(id)]).first?.first else { return nil }
            return (source.string == "md" ? 1 : 0, id)
        }.sorted { $0 < $1 }
        let sought = Sought(phrase, by: isStrict ? surname : [])
        var found = Found()
        for (isMarkdown, id) in rows {
            let book = id >> IndexSchema.pageBits
            if found.holds(book) { found.change(book) { $0.pages.append(id) }; continue }
            guard let row = try db.run("SELECT page, z FROM pages WHERE id = ?", [.integer(id)]).first else { continue }
            let text = try IndexedText.letters(row[1])
            guard let passage = sought.passage(in: isMarkdown == 1 ? Self.markdown.replacing(in: text, with: "") : text) else { continue }
            let mention = Mention(page: id, number: row[0], passage: passage)
            found[book, default: (mention, [])].pages.append(id)
        }
        return found
    }

    /// With copies of one book counted once, the books that name it on most pages first.
    static func oncePerCopy(_ found: Found, _ copies: BookGroups) -> [JSONValue] {
        let pages = found.values.map(\.pages.count), most = pages.indices.sorted { (pages[$1], $0) < (pages[$0], $1) }
        var told = Set<Int64>()
        return most.filter { told.insert(copies.of(found.keys[$0])).inserted }.map { n in
            let first = found.values[n].first
            return .object(JSONObject([("book", .number(found.keys[n])), ("rowid", .number(first.page)), ("page", first.number.json), ("passage", .string(first.passage))]))
        }
    }

    /// A phrase being looked for on pages, where with an author it must stand as a title of theirs: "London, Barbara.
    /// Photography." and not "A Philosophy of Photography. London".
    private struct Sought {
        private let isShort: Bool, plain: Pattern, exact: Pattern

        init(_ phrase: Letters, by author: Letters) {
            isShort = TitleWords.of(phrase).count <= Bookshelf.shortTitle
            let parts = TitleWords.all(phrase).prefix(Mentions.maxPhrase)
            func pattern(_ parts: [Letters]) -> Pattern {
                let named = "(?P<title>\(parts.map(Pattern.escaped).joined(separator: #"[\W_]+"#)))"
                if author.isEmpty { return Pattern(named, ignoresCase: true) }
                return Pattern("\\b\(Pattern.escaped(author))\\b.{0,\(Mentions.byAuthor)}?[.,:;)]\\s*\(quote)\(named)\(quote)\\s*[.,:;(]", ignoresCase: true)
            }
            (plain, exact) = (pattern(parts.map(TitleWords.folded)), pattern(Array(parts)))
        }

        /// The words around the phrase, with it marked as the index marks matches; nil when it is only a phrase.
        func passage(in text: Letters) -> String? {
            let line = TitleWords.oneLine(text).composed, folded = TitleWords.folded(line)
            // Without accents where that keeps every letter in its place, which is nearly always.
            let isPlain = folded.count == line.count
            guard let title = (isPlain ? plain : exact).search(isPlain ? folded : line)?.place("title") else { return nil }
            let isCited = line[title.lowerBound].traits.contains(.upper) && year.isIn(line.cut(title.upperBound, title.upperBound + citedWithin))
            if isShort && !isCited { return nil }
            let before = line.cut(title.lowerBound - around, title.lowerBound), after = line.cut(title.upperBound, title.upperBound + around)
            return "…\(before.string)\u{2}\(line[title].string)\u{3}\(after.string)…"
        }
    }
}
