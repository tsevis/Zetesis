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

    /// Catches papers lost from the list by a person who had put them in the trays of the old desk.
    @Test func whatLayInTheTraysToReadIsKeptForLater() throws {
        let old = StudyRecord().putting("a", in: .toRead).putting("b", in: .reading).putting("c", in: .done)
        #expect(old.later == ["a", "b"])
        #expect(old.keeping(["b"], false).later == ["a"])
        #expect(old.keeping(["d", "a"], true).later == ["d", "a", "b"])
    }

    @Test func whatWasDecidedComesBackAsItWasKept() throws {
        let record = StudyRecord().putting("a", in: .reading).calling(["b"], paper: true)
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

    private static func wall(_ place: PaperWall.Place = .all, _ order: PaperWall.Order = .essential, find: String = "",
                             record: StudyRecord = StudyRecord()) -> [Int64] {
        let topics = [1: "Mosaics", 2: "New", 3: "New"]
        let books = books.mapValues { old in
            Book(id: old.id, key: old.key, title: old.title, author: "", topic: topics[Int(old.id)] ?? "", tags: [], autoTopic: false, files: [],
                 markdown: [], folder: nil, images: 0, pages: 8, added: .distantPast)
        }
        let papers = Papers(catalog: mosaics, record: record, books: books)
        return PaperWall(papers: papers, books: books, record: record).papers(place, order, find: find)
    }

    /// Catches the wall that shows a paper five times because the library has five copies of it.
    @Test func thePapersMostOthersBuildOnStandFirstAndACopyDoesNotStandBesideAnother() {
        #expect(Self.wall() == [1, 3, 4])
        #expect(Self.wall(.all, .newest) == [3, 1, 4])
    }

    /// Catches the paper that says nothing of itself because the copy on the wall was read badly.
    @Test func aPaperIsAboutWhatAnyOfItsCopiesSays() {
        var other = Self.entry(2, title: "Jigsaw image mosaics", author: "Kim", year: "2002")
        other.about = "Tiles of any shape."
        let papers = Papers(catalog: PaperCatalog(papers: [Self.entry(1, title: "Jigsaw Image Mosaics", author: "Kim", year: ""), other], missing: []),
                            record: StudyRecord(), books: Self.books)
        #expect(papers.about(1) == "Tiles of any shape.")
    }

    @Test func aCopyInAnotherTopicStillStandsThere() {
        #expect(Self.wall(.topic("New")) == [2, 3])
        #expect(Self.wall(.buildingOn(1)) == [3, 4])
        #expect(Self.wall(.later, record: StudyRecord().keeping(["key4"], true)) == [4])
    }

    @Test func aPaperIsFoundByPartsOfItsTitleAndAuthorWithoutAccents() {
        #expect(Self.wall(find: "ραβεννας μαυρ") == [3])
        #expect(Self.wall(find: "2002 pella") == [1])
        #expect(Self.wall(find: "  ").count == 3)
        #expect(Self.wall(find: "nothing").isEmpty)
    }

    @Test(arguments: [("S. Battiato, G. Di Blasi, G. Gallo", ["Battiato", "Blasi", "Gallo"]), ("Hürst, W.; Snoek, C.G.M.", ["Hürst", "Snoek"]),
                      ("Kin Chung Kwan", ["Kwan"]), ("J. Marks, B. Andalman, B.", ["Marks", "Andalman"]), ("D. Lane and P. King", ["Lane", "King"]), ("", [])])
    func theAuthorsAreNamedByTheirSurnames(author: String, surnames: [String]) {
        #expect(PaperCitation(book: Self.book(1, "k", author: author), entry: nil).surnames == surnames)
    }
}
