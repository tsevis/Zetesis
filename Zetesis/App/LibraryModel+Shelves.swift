import AppKit

/// What the shelves need of the library.
extension LibraryModel {
    static let showsShelvesKey = "showsShelves"
    static let listsBooksKey = "listsBooks"
    static let arrangementKey = "arrangement"

    /// The chosen order runs across topics, so the books are not kept together by topic.
    var isSortedAcrossTopics: Bool { sortOrder == .added || sortOrder == .hits }

    /// Pages found per book; a book that only its title matched has none.
    var pagesFound: [Int64: Int] {
        let titles = Dictionary(outcome.titleMatches.map { ($0.id, 0) }) { first, _ in first }
        return titles.merging(outcome.hits.map { ($0.book.id, $0.pages) }) { $1 }
    }

    /// The shelves at this distance, as wide as the window leaves them.
    func shelfRows(_ zoom: ShelfZoom, width: Double) -> [ShelfRow] {
        let plan = ShelfPlan(zoom: zoom, found: isQuerying ? pagesFound : nil,
                             facesOut: cartTopic.map(isStarting) ?? false)
        let font = zoom.level == .wall ? ShelfRowView.tileLabelFont : ShelfRowView.labelFont
        let padding = zoom.level == .wall ? 0 : 2 * ShelfRowView.platePadding
        let sections = plan.sections(shelfGroups(zoom.level), traits: covers.traits(for:))
        return plan.layout.rows(sections, width: width) { name in
            (name as NSString).size(withAttributes: [.font: font]).width.rounded(.up) + padding
        }
    }

    /// All the books stand by topic or by language, unless an order was asked for that runs across topics.
    private func shelfGroups(_ level: ShelfZoom.Level) -> [(name: String?, books: [Book])] {
        // Copies of one book stand together, unless an order was asked for that parts them.
        let books = isQuerying || isSortedAcrossTopics ? shelfBooks
            : DuplicateShelving.together(shelfBooks, groups: twins.groups.map(\.books))
        func ordered(_ books: [Book]) -> [Book] {
            level == .wall && !isSortedAcrossTopics ? ShelfPlan.byColour(books, traits: covers.traits(for:)) : books
        }
        guard (isQuerying ? searchedShelf : place(in: .shelves)) == .all, !isSortedAcrossTopics else { return [(nil, ordered(books))] }
        if arrangement == .language {
            let byLanguage = Dictionary(grouping: books, by: languages.code(of:))
            return languageCodes.compactMap { code in byLanguage[code].map { (BookFact.language.name(of: code), ordered($0)) } }
        }
        let byTopic = Dictionary(grouping: books, by: \.topic)
        return topics.compactMap { topic in
            byTopic[topic.name].map { (Topic.displayName(topic.name), ordered($0)) }
        }
    }

    func readerTarget(for book: Book, page: Int, rowid: Int64?) -> ReaderTarget {
        let terms = QueryParser.highlightTerms(outcome.text).map(\.text)
        return ReaderTarget(bookID: book.id, key: book.key, query: outcome.query, terms: terms, page: page, rowid: rowid,
                            nearest: outcome.meaningPages?[book.id])
    }

    /// Under the window's title: what was found, or how many books are shown.
    var resultsSubtitle: String {
        if isSearching { return String(localized: "Searching…") }
        if isQuerying {
            let hits = visibleHits
            let pages = hits.reduce(0) { $0 + $1.pages }
            let ms = Int((outcome.elapsed * 1000).rounded())
            return String(localized: "Pages: \(pages.formatted()) · books: \(hits.count.formatted()) · \(ms) ms")
        }
        if shelf == .lacking { return String(localized: "Missing: \(shownReport.missing.count)") }
        if shelf == .finding { return String(localized: "Books and papers on the internet") }
        if shelf == .wanted { return String(localized: "Wanted: \(wants.count)") }
        if shelf == .formats { return String(localized: "\(reportDesk.toConvert.convertible.count) books in other formats") }
        if shelf == .study { return String(localized: "\(papers.ids.count) papers") }
        if shelf == .library { return String(localized: "\(count(on: .all)) books") }
        if shelf == .globe { return String(localized: "\(globe.atlas.placed) books on the map") }
        if shelf == .galaxy { return String(localized: "\(booksByID.count) books") }
        if shelf == .window { return String(localized: "Books you do not have") }
        if shelf == .suggestions { return String(localized: "\(suggestions.count) books") }
        if shelf == .duplicates { return String(localized: "Duplicates: \(twins.groups.count)") }
        return String(localized: "\(shelfBooks.count) books")
    }
}
