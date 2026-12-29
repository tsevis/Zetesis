import Foundation
import Testing

@Suite struct PapersTests {
    private static func book(_ id: Int64, _ key: String, author: String = "") -> Book {
        Book(id: id, key: key, title: key, author: author, topic: "", tags: [], autoTopic: false, files: [], markdown: [],
             folder: nil, images: 0, pages: 8, added: .distantPast)
    }

    private static func entry(_ book: Int64, sure: Bool = true, title: String = "", author: String = "", year: String = "",
                              cites: [Int64] = []) -> PaperCatalog.Entry {
        PaperCatalog.Entry(book: book, sure: sure, title: title, author: author, year: year, doi: "", arxiv: "", cites: cites)
    }

    private static let books = Dictionary(uniqueKeysWithValues: (1...5).map { (Int64($0), book(Int64($0), "key\($0)")) })

    @Test func whatThePersonSaysOutweighsTheEngine() {
        let catalog = PaperCatalog(papers: [Self.entry(1), Self.entry(2), Self.entry(3, sure: false)], missing: [])
        let record = StudyRecord().calling(["key2"], paper: false).calling(["key5"], paper: true)
        let papers = Papers(catalog: catalog, record: record, books: Self.books)
        #expect(papers.ids == [1, 5])
        #expect(papers.doubtful == [3])
        #expect(Papers(catalog: catalog, record: record.calling(["key3"], paper: true), books: Self.books).doubtful.isEmpty)
    }

    @Test func theThreadRunsBothWaysAndLeavesOutWhatIsNoLongerAPaper() {
        let catalog = PaperCatalog(papers: [Self.entry(1), Self.entry(2, cites: [1]), Self.entry(3, cites: [1, 2]), Self.entry(4, cites: [2])],
                                   missing: [])
        let papers = Papers(catalog: catalog, record: StudyRecord().calling(["key4"], paper: false), books: Self.books)
        #expect(papers.before(3) == [1, 2])
        #expect(papers.after(1) == [2, 3])
        #expect(papers.after(2) == [3])
    }

    @Test func aPaperTheLibraryHasTwiceIsNamedOnceInAThread() {
        let catalog = PaperCatalog(papers: [Self.entry(1, title: "Jigsaw Image Mosaics"), Self.entry(2, title: "Jigsaw image mosaics"),
                                            Self.entry(3, title: "Another", cites: [1, 2])], missing: [])
        #expect(Papers(catalog: catalog, record: StudyRecord(), books: Self.books).before(3) == [1])
    }

    /// Catches the copy of a paper that stays unread when another copy of it was put away as read.
    @Test func aPaperIsInOneTrayAndItsCopiesAreInNone() {
        let record = StudyRecord().putting("a", in: .toRead).putting("b", in: .reading).placing("c", in: .done, copies: ["a", "c"])
        #expect(record.trays[.toRead] == [] && record.trays[.reading] == ["b"] && record.trays[.done] == ["c"])
        #expect(record.placing("b", in: nil, copies: ["b"]).trays[.reading] == [])
    }

    /// Catches the update after which nobody's papers for later are there: what was kept before knows nothing of corrections.
    @Test func whatWasKeptBeforeCorrectionsIsStillRead() throws {
        let old = Data(#"{"kinds":{"a":true},"trays":["toRead",["b"]]}"#.utf8)
        let record = try JSONDecoder().decode(StudyRecord.self, from: old)
        #expect(record.kinds == ["a": true] && record.trays[.toRead] == ["b"] && record.corrections.isEmpty && record.answers.isEmpty)
    }

    /// Catches the correction that shows in the list but not in the citation, or that parts a paper from its copies' readers.
    @Test func whatThePersonCorrectsIsTheTitleTheAuthorsAndTheYearEverywhere() {
        let fixed = StudyRecord.Correction(title: "Jigsaw Image Mosaics", author: "J. Kim, F. Pellacini", year: "2002")
        let record = StudyRecord().correcting("key2", fixed).correcting("key5", fixed).calling(["key5"], paper: true)
        let catalog = PaperCatalog(papers: [Self.entry(1, title: "Jigsaw Image Mosaics"), Self.entry(2, title: "kim02 final pr", author: "Old Unit"),
                                            Self.entry(3, title: "Another", cites: [2])], missing: [])
        let papers = Papers(catalog: catalog, record: record, books: Self.books)
        let citation = PaperCitation(book: Self.book(2, "key2", author: "Old Unit"), entry: papers.entry(2))
        #expect(citation.text == "J. Kim, F. Pellacini. Jigsaw Image Mosaics. 2002.")
        #expect(papers.copies(of: 1) == [1, 2, 5] && papers.weight(1) == 1)
        #expect(papers.unlabelled == [1, 3])
        #expect(Papers(catalog: catalog, record: record.correcting("key2", nil), books: Self.books).entry(2)?.title == "kim02 final pr")
    }

    /// Catches a work the person said no to coming back, and one that no paper of the topic cites standing under it.
    @Test func theRootsThatAreMissingAreOfTheTopicAndNotRefused() {
        let work = { (id: String, by: [Int64]) in PaperCatalog.MissingWork(id: id, title: "Work \(id)", author: "", year: "", by: by) }
        let roots = { (topic: String?, record: StudyRecord, onlyWanted: Bool) in
            MissingRoots(works: [work("few", [1, 4]), work("many", [1, 2, 3]), work("gone", [5])], papers: [1, 2, 3, 4], topics: [1: "A", 4: "A", 2: "B", 3: "B"],
                         answers: record.answers).standing(topic: topic, onlyWanted: onlyWanted, find: "").map { "\($0.work.id) \($0.citing.count)" }
        }
        #expect(roots(nil, StudyRecord(), false) == ["many 3", "few 2"])
        #expect(roots("A", StudyRecord(), false) == ["few 2", "many 1"])
        let refused = StudyRecord().answering("many", .no).answering("few", .wanted)
        #expect(roots(nil, refused, false) == ["few 2"] && roots(nil, refused, true) == ["few 2"])
        #expect(roots(nil, refused.answering("many", nil), false) == ["many 3", "few 2"])
    }

    @Test func whatWasDecidedComesBackAsItWasKept() throws {
        let record = StudyRecord().putting("a", in: .reading).calling(["b"], paper: true).answering("w", .wanted)
            .correcting("a", StudyRecord.Correction(title: "T", author: "A", year: "2001"))
        #expect(try JSONDecoder().decode(StudyRecord.self, from: JSONEncoder().encode(record)) == record)
    }

    @Test func bibtexPartsTheAuthorsAndTellsTwoPapersOfOneYearApart() {
        let first = PaperCitation(book: Self.book(1, "k", author: "Y. Liu, O. Veksler and O. Juan"),
                                  entry: Self.entry(1, title: "Generating Classic Mosaics & Graph_Cuts", year: "2010"))
        let text = PaperCitation.bibtex([first, first])
        #expect(text.contains("author = {Y. Liu and O. Veksler and O. Juan}"))
        #expect(text.contains("title = {Generating Classic Mosaics \\& Graph\\_Cuts}"))
        #expect(text.contains("@article{liu2010generating,") && text.contains("@article{liu2010generating-2,"))
    }

    private static let mosaics = PaperCatalog(papers: [
        entry(1, title: "Jigsaw Image Mosaics", author: "J. Kim, F. Pellacini", year: "2002"),
        entry(2, title: "Jigsaw image mosaics", author: "Kim", year: "2002"),
        entry(3, title: "Ψηφιδωτά της Ραβέννας", author: "Άννα Μαύρου", year: "2020", cites: [1, 2]),
        entry(4, title: "Another", author: "X. Y", year: "", cites: [1, 2, 3]),
    ], missing: [])

    private static func listed(_ place: PaperList.Place = .all, _ order: PaperList.Order = .essential, find: String = "",
                             record: StudyRecord = StudyRecord()) -> [Int64] {
        let topics = [1: "Mosaics", 2: "New", 3: "New"]
        let books = books.mapValues { old in
            Book(id: old.id, key: old.key, title: old.title, author: "", topic: topics[Int(old.id)] ?? "", tags: [], autoTopic: false, files: [],
                 markdown: [], folder: nil, images: 0, pages: 8, added: .distantPast)
        }
        let papers = Papers(catalog: mosaics, record: record, books: books)
        return PaperList(papers: papers, books: books, record: record).papers(place, order, find: find)
    }

    /// Catches the list that shows a paper five times because the library has five copies of it.
    @Test func thePapersMostOthersBuildOnStandFirstAndACopyDoesNotStandBesideAnother() {
        #expect(Self.listed() == [1, 3, 4])
        #expect(Self.listed(.all, .newest) == [3, 1, 4])
    }

    /// Catches the paper that says nothing of itself because the copy in the list was read badly.
    @Test func aPaperIsAboutWhatAnyOfItsCopiesSays() {
        var other = Self.entry(2, title: "Jigsaw image mosaics", author: "Kim", year: "2002")
        other.about = "Tiles of any shape."
        let papers = Papers(catalog: PaperCatalog(papers: [Self.entry(1, title: "Jigsaw Image Mosaics", author: "Kim", year: ""), other], missing: []),
                            record: StudyRecord(), books: Self.books)
        #expect(papers.about(1) == "Tiles of any shape.")
    }

    @Test func aCopyInAnotherTopicStillStandsThere() {
        #expect(Self.listed(.topic("New")) == [2, 3])
        #expect(Self.listed(.buildingOn(1)) == [3, 4])
        let record = StudyRecord().putting("key4", in: .toRead).putting("key1", in: .done)
        #expect(Self.listed(.tray(.toRead), record: record) == [4] && Self.listed(.tray(.done), record: record) == [1])
        // A copy that was read is read, whichever of them the list names.
        #expect(Self.listed(.unread, record: record) == [3, 4])
        #expect(Self.listed(.unlabelled, record: record) == [4])
    }

    @Test func aPaperIsFoundByPartsOfItsTitleAndAuthorWithoutAccents() {
        #expect(Self.listed(find: "ραβεννας μαυρ") == [3])
        #expect(Self.listed(find: "2002 pella") == [1])
        #expect(Self.listed(find: "  ").count == 3)
        #expect(Self.listed(find: "nothing").isEmpty)
    }

    @Test(arguments: [("S. Battiato, G. Di Blasi, G. Gallo", ["Battiato", "Blasi", "Gallo"]), ("Hürst, W.; Snoek, C.G.M.", ["Hürst", "Snoek"]),
                      ("Kin Chung Kwan", ["Kwan"]), ("J. Marks, B. Andalman, B.", ["Marks", "Andalman"]), ("D. Lane and P. King", ["Lane", "King"]), ("", [])])
    func theAuthorsAreNamedByTheirSurnames(author: String, surnames: [String]) {
        #expect(PaperCitation(book: Self.book(1, "k", author: author), entry: nil).surnames == surnames)
    }

    /// Papers whose titles were read badly may share the bad title: what is written for one is not true of the other.
    @Test func aTitleIsPutRightForOnePaperOnly() {
        let right = StudyRecord.Correction(title: "Stippling", author: "Secord", year: "2002")
        let one = StudyRecord().correcting("a", right, title: "Microsoft Word", copies: ["a", "b"])
        #expect(one.corrections == ["a": right])
        // Of true copies, the year of one is the year of the other, and both go back together.
        let both = StudyRecord().correcting("a", right, title: "Stippling", copies: ["a", "b"])
        #expect(both.corrections == ["a": right, "b": right])
        #expect(both.correcting("a", nil, title: "Stippling", copies: ["a", "b"]).corrections.isEmpty)
    }
}
