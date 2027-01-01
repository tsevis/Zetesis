import Foundation

/// The papers of the library: which they are, which of them are in the list, and what was decided of them.
extension LibraryModel {
    var papers: Papers { study.papers(books: booksByID, revision: booksRevision) }

    /// The book stands on the shelves: a paper does only when papers are not kept apart, or not from its own topic's shelf,
    /// or while searching.
    func isShelved(_ book: Book) -> Bool {
        isQuerying || !study.keepsPapersApart || paperShelves.contains(book.topic) || !papers.ids.contains(book.id)
    }

    /// The papers of a topic that its shelf leaves out.
    func papersApart(in topic: String) -> Int {
        paperShelves.contains(topic) ? 0 : papersKept(in: topic)
    }

    /// The papers that stand on a topic's shelf because the person wants them there.
    func papersWelcome(in topic: String) -> Int { paperShelves.contains(topic) ? papersKept(in: topic) : 0 }

    private func papersKept(in topic: String) -> Int {
        guard study.keepsPapersApart, !isQuerying else { return 0 }
        return papers.ids.count { booksByID[$0]?.topic == topic }
    }

    func welcomePapers(_ isOn: Bool = true, on topic: String) {
        guard let library, paperShelves.contains(topic) != isOn else { return }
        PaperShelves.set(isOn, topic, for: library)
        paperShelves = PaperShelves.load(for: library)
    }

    private var paperList: PaperList { PaperList(papers: papers, books: booksByID, record: study.record) }

    /// The papers of the place, in their order. What is looked for is looked for in all of them.
    var listedPapers: [Book] {
        paperList.papers(study.find.isEmpty ? studyPlace : .all, study.order, find: study.find).compactMap { booksByID[$0] }
    }

    /// The papers of a topic, each once, those most cited first.
    func papersOf(_ topic: String) -> [Int64] { paperList.papers(.topic(topic), .essential, find: "") }

    /// The topics that have papers, those with most papers first.
    var paperTopics: [(name: String, count: Int)] { paperList.topics }

    /// How many papers a place has, whatever is looked for.
    func countOfPapers(in place: PaperList.Place) -> Int { paperList.papers(place, .essential, find: "").count }

    /// The works that papers of a topic cite and the library lacks.
    func missingWorks(of topic: String) -> [MissingWorks.Work] {
        let ids = papers.ids
        let topics = Dictionary(ids.compactMap { id in booksByID[id].map { (id, $0.topic) } }) { first, _ in first }
        return MissingWorks(works: study.catalog.missing, papers: ids, topics: topics, answers: study.record.answers).standing(topic: topic)
    }

    func paperTitle(_ book: Book) -> String { paperCitation(book).title }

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

    /// Goes to a paper in the list, wherever it is.
    func showPaper(_ book: Book) {
        let papers = papers
        // Of a paper's copies the list has only one.
        let isIt: (Book) -> Bool = { papers.isSame($0.id, book.id) }
        if !listedPapers.contains(where: isIt) { showPapers(.topic(book.topic)) }
        study.sought = listedPapers.first(where: isIt)?.id
        selectedBookIDs = [study.sought ?? book.id]
    }

    func showPapers(_ place: PaperList.Place) { (study.place, study.find) = (place, "") }

    /// How far the person is with a paper; nil when it was not read.
    func tray(of book: Book) -> StudyRecord.Tray? { study.record.tray(ofAny: keysOfCopies(of: book)) }

    func put(_ book: Book, in tray: StudyRecord.Tray?) {
        decide(study.record.placing(book.key, in: tray, copies: keysOfCopies(of: book)), named: String(localized: "Reading Progress"))
    }

    /// The person writes the label of a paper; nil goes back to what the engine read.
    func correct(_ book: Book, _ label: StudyRecord.Correction?) {
        let record = study.record.correcting(book.key, label, title: paperTitle(book), copies: keysOfCopies(of: book))
        decide(record, named: String(localized: "Correct the Details"))
    }

    func answer(_ work: MissingWorks.Work, _ answer: StudyRecord.Answer?) {
        say(answer, to: FoundWork(work.work), named: String(localized: "Missing from the Course"))
    }

    /// What the person says to a work the library lacks. What they want goes to their list too.
    func say(_ answer: StudyRecord.Answer?, to work: FoundWork, named: String) {
        let record = study.record.answering(work.id, answer)
        decide(answer == .wanted ? record.wanting(work) : record.unwanting(work, marked: markable), named: named)
    }

    func keysOfCopies(of book: Book) -> [String] { papers.copies(of: book.id).compactMap { booksByID[$0]?.key } }

    /// The person says what an item is, whatever the engine thought.
    func call(_ books: [Book], paper: Bool) {
        let named = paper ? String(localized: "It Is a Paper") : String(localized: "It Is a Book")
        decide(study.record.calling(books.map(\.key), paper: paper), named: named)
    }

    /// Keeps a decision; ⌘Z takes it back.
    func decide(_ record: StudyRecord, named name: String) {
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
