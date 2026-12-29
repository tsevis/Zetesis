import Foundation

/// The papers of the library: which they are, which of them stand on the wall, and what is kept for later.
extension LibraryModel {
    var papers: Papers { study.papers(books: booksByID, revision: booksRevision) }

    /// The book stands on the shelves: a paper does only when papers are not kept apart, or while searching.
    func isShelved(_ book: Book) -> Bool { isQuerying || !study.keepsPapersApart || !papers.ids.contains(book.id) }

    /// The papers of a topic that its shelf leaves out.
    func papersApart(in topic: String) -> Int {
        guard study.keepsPapersApart, !isQuerying else { return 0 }
        return papers.ids.count { booksByID[$0]?.topic == topic }
    }

    private var paperWall: PaperWall { PaperWall(papers: papers, books: booksByID, record: study.record) }

    /// The papers on the wall, in their order.
    var papersOnWall: [Book] { paperWall.papers(study.place, study.order, find: study.find).compactMap { booksByID[$0] } }

    /// The topics that have papers, those with most papers first.
    var paperTopics: [(name: String, count: Int)] { paperWall.topics }

    /// How many papers are kept for later.
    var papersKept: Int { paperWall.papers(.later, .essential, find: "").count }

    /// The works that papers of the library cite and it lacks, with those papers.
    var missingWorks: [(work: PaperCatalog.MissingWork, citing: [Int64])] {
        let ids = papers.ids
        return study.catalog.missing.map { ($0, $0.by.filter(ids.contains)) }.filter { !$0.1.isEmpty }
    }

    func paperTitle(_ book: Book) -> String { papers.entry(book.id)?.title ?? book.title }

    /// "Alejo Hausner · 2001"
    func paperByline(_ book: Book) -> String {
        let citation = paperCitation(book)
        return [citation.author, citation.year].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func paperCitation(_ book: Book) -> PaperCitation { PaperCitation(book: book, entry: papers.entry(book.id)) }

    /// "Kim, Pellacini · 2002", "Battiato et al. · 2006"
    func paperNames(_ book: Book) -> String {
        let citation = paperCitation(book), names = citation.surnames
        let people = names.count > 2 ? String(localized: "\(names[0]) et al.") : names.joined(separator: ", ")
        return [people, citation.year].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Goes to a paper on the wall, wherever it stands.
    func showPaper(_ book: Book) {
        let papers = papers
        // Of a paper's copies only one stands on the wall.
        let stands: (Book) -> Bool = { papers.isSame($0.id, book.id) }
        if !papersOnWall.contains(where: stands) { showPapers(.all) }
        study.sought = papersOnWall.first(where: stands)?.id
        selectedBookIDs = [study.sought ?? book.id]
    }

    func showPapers(_ place: PaperWall.Place) { (study.place, study.find) = (place, "") }

    /// A copy of the paper is kept to read later.
    func isKeptForLater(_ book: Book) -> Bool {
        let later = study.record.later
        return !later.isEmpty && copies(of: book).contains(where: later.contains)
    }

    func keepForLater(_ book: Book, _ isKept: Bool) {
        let record = study.record.keeping(copies(of: book), false)
        decide(isKept ? record.keeping([book.key], true) : record, named: String(localized: "Keep for Later"))
    }

    private func copies(of book: Book) -> [String] { papers.copies(of: book.id).compactMap { booksByID[$0]?.key } }

    /// The person says what an item is, whatever the engine thought.
    func call(_ books: [Book], paper: Bool) {
        let named = paper ? String(localized: "It Is a Paper") : String(localized: "It Is a Book")
        decide(study.record.calling(books.map(\.key), paper: paper), named: named)
    }

    /// Keeps a decision; ⌘Z takes it back.
    private func decide(_ record: StudyRecord, named name: String) {
        guard let library else { return }
        let before = study.record
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                if model.library == library { model.decide(before, named: name) }
            }
        }
        undoManager?.setActionName(name)
        study.record = record
        StudyStore.save(record, for: library)
    }
}
