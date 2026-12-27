import AppKit

/// What the shelves need of the library.
extension LibraryModel {
    static let showsShelvesKey = "showsShelves"

    /// Suggestions and My Library are lists of findings, not of books, so they keep their own views.
    var isShowingShelves: Bool {
        showsShelves && engine != nil && (isQuerying || (shelf != .suggestions && shelf != .report && shelf != .duplicates))
    }

    /// The galaxy stays while searching: the books found light up in it.
    var isShowingGalaxy: Bool { shelf == .galaxy && engine != nil }

    var isShowingReport: Bool { shelf == .report && !isQuerying && engine != nil }

    /// The chosen order runs across topics, so the books are not kept together by topic.
    var isSortedAcrossTopics: Bool { sortOrder == .added || sortOrder == .hits }

    /// Pages found per book; a book that only its title matched has none.
    var pagesFound: [Int64: Int] {
        let titles = Dictionary(outcome.titleMatches.map { ($0.id, 0) }) { first, _ in first }
        return titles.merging(outcome.hits.map { ($0.book.id, $0.pages) }) { $1 }
    }

    /// The shelves at this distance, as wide as the window leaves them.
    func shelfRows(_ zoom: ShelfZoom, width: Double) -> [ShelfRow] {
        let plan = ShelfPlan(zoom: zoom, found: isQuerying ? pagesFound : nil)
        let font = zoom.level == .wall ? ShelfRowView.tileLabelFont : ShelfRowView.labelFont
        let sections = plan.sections(shelfGroups(zoom.level), traits: covers.traits(for:))
        return plan.layout.rows(sections, width: width) { name in
            (name as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
        }
    }

    /// All the books stand by topic, unless an order was asked for that runs across topics.
    private func shelfGroups(_ level: ShelfZoom.Level) -> [(name: String?, books: [Book])] {
        // Copies of one book stand together, unless an order was asked for that parts them.
        let books = isQuerying || isSortedAcrossTopics ? shelfBooks
            : DuplicateShelving.together(shelfBooks, groups: twins.groups.map(\.books))
        func ordered(_ books: [Book]) -> [Book] {
            level == .wall && !isSortedAcrossTopics ? ShelfPlan.byColour(books, traits: covers.traits(for:)) : books
        }
        guard shelf == .all, !isSortedAcrossTopics else { return [(nil, ordered(books))] }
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
        if shelf == .report {
            let shown = shownReport
            return switch reportDesk.tab {
            case .missing: String(localized: "Missing: \(shown.missing.count)")
            case .duplicates: String(localized: "Duplicates: \(shown.duplicates.count)")
            case .convert: String(localized: "\(reportDesk.toConvert.convertible.count) books in other formats")
            }
        }
        if shelf == .suggestions { return String(localized: "\(suggestions.count) books") }
        if shelf == .duplicates { return String(localized: "Duplicates: \(twins.groups.count)") }
        return String(localized: "\(shelfBooks.count) books")
    }
}
