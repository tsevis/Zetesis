import CoreGraphics
import Foundation
import Testing

@Suite struct ShopWindowTests {
    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day))!
    }

    private static func book(_ title: String, author: String = "", year: String = "", courses: Int = 0) -> WindowBook {
        WindowBook(id: title + author, title: title, author: author, year: year, courses: courses)
    }

    private static func evidence(_ title: String, by author: String = "A. Writer", citedIn books: [Int64], votes shares: [String: Double]?,
                                 closeness: Float = 0.7, courses: Int = 0, isOfHeading: Bool = false) -> WindowJudge.Evidence {
        .init(book: book(title, author: author, courses: courses), mentions: books.map { .init(book: $0, rowid: $0 << 17, page: 1, passage: "") },
              vote: shares.map { TopicVote(shares: $0, closeness: closeness) }, isOfHeading: isOfHeading)
    }

    /// Books 1–4 are of looms, 5–8 of type, 9–12 of mosaics.
    private static let judge = WindowJudge(
        topics: Dictionary(uniqueKeysWithValues: (1...12).map { (Int64($0), $0 < 5 ? "Looms" : $0 < 9 ? "Type" : "Mosaics") }),
        words: TopicWords(["Hand Weaving", "Tablet Weaving", "Weaving Patterns", "Looms of Greece"].map { .init(text: $0, topic: "Looms") }
            + ["Type and Layout", "Modern Type", "The Type Specimen", "Grid Systems", "Patterns of Letters"].map { .init(text: $0, topic: "Type") }
            + ["Roman Mosaics", "Byzantine Mosaics", "Mosaics of Ravenna", "Greek Pavements"].map { .init(text: $0, topic: "Mosaics") }
            + (0..<12).map { .init(text: "Essay \($0)", topic: "Other") }))

    @Test func decemberIsWinterAndSummerInTheSouth() {
        #expect(Season(Self.day(2026, 12, 28), region: "GR") == .winter)
        #expect(Season(Self.day(2026, 3, 1), region: "GR") == .spring)
        #expect(Season(Self.day(2026, 12, 28), region: "AU") == .summer)
    }

    @Test func aBookGoesWhereItBelongsHoweverManyOfAnotherTopicCiteIt() {
        // An embroidery book that design books cite too.
        let stitches = Self.evidence("Stitch Patterns for Embroidery", citedIn: [5, 6, 1], votes: ["Looms": 0.8, "Type": 0.1])
        #expect(Self.judge.window("Type", of: [stitches]).isEmpty)
        #expect(Self.judge.window("Looms", of: [stitches]).count == 1)
    }

    @Test func oneCitationAloneIsNotEnough() {
        let strange = Self.evidence("Strange", citedIn: [5], votes: ["Looms": 0.65])
        let known = Self.evidence("Known", citedIn: [1], votes: ["Looms": 0.65])
        #expect(Self.judge.window("Looms", of: [strange, known]).map(\.title) == ["Known"])
    }

    @Test func aBookLikeNoneOfTheLibraryStaysOut() {
        let virus = Self.evidence("The Virus", citedIn: [9, 10], votes: ["Mosaics": 0.9], closeness: 0.5)
        #expect(Self.judge.window("Mosaics", of: [virus]).isEmpty)
    }

    @Test func theWordThatMakesATopicBringsABookFiledElsewhere() {
        let demus = Self.evidence("Byzantine Mosaic Decoration", citedIn: [5, 6], votes: ["Other": 0.7, "Mosaics": 0.2])
        let church = Self.evidence("Byzantine Churches", citedIn: [5, 6], votes: ["Other": 0.7, "Mosaics": 0.2])
        #expect(Self.judge.window("Mosaics", of: [demus, church]).map(\.title) == ["Byzantine Mosaic Decoration"])
    }

    /// Catches a topic of a few books, Architecture among two thousand, that never gets a window.
    @Test func aTopicOutvotedByLargerOnesHasTheBooksOfItsHeading() {
        let few = ["Mosaics": 0.2, "Type": 0.6]
        let books = [Self.evidence("Core", by: "A", citedIn: [], votes: few, courses: 60, isOfHeading: true),
                     Self.evidence("Rarely Taught", by: "B", citedIn: [], votes: few, courses: 20, isOfHeading: true),
                     Self.evidence("Of Another Heading", by: "C", citedIn: [], votes: few, courses: 900)]
        #expect(Self.judge.window("Mosaics", of: books).map(\.title) == ["Core"])
    }

    /// Catches Human Machine Interface asking for typography, after the books on type that stood there by mistake.
    @Test func onlyTheHeadingIsAskedWhereOneIsKnown() {
        let titles = ["Shuttle Type", "Shuttle Type in Greece", "Type of the Shuttle"].map { TopicWords.Title(text: $0, topic: "Looms") }
        let words = TopicWords(titles + (0..<9).map { .init(text: "Essay \($0)", topic: "Other") })
        #expect(words.asking(about: "Looms", headings: ["weaving"]) == ["weaving"])
        #expect(Set(words.asking(about: "Looms", headings: [])) == ["shuttle", "type"])
    }

    /// Catches a book that librarians number under the heading, and whose subjects say it in other words, being lost.
    @Test func aBookIsOfItsHeadingByItsNumberToo() throws {
        let address = try #require(OpenLibrary.core(of: "human-computer interaction"))
        let query = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
        #expect(query?.contains("ddc:(005.437* OR 004.019*)") == true)
        let answer = Data(#"{"docs": [{"key": "/works/1", "title": "Usable Things", "author_name": ["A. Writer"], "subject": ["Usability"], "ddc": ["005.437"]}]}"#.utf8)
        let book = try #require(OpenLibrary.books(in: answer).first)
        #expect(SubjectHeadings.isFiled(under: "human-computer interaction", book.subjects, numbers: book.numbers))
        #expect(!SubjectHeadings.isFiled(under: "typography", book.subjects, numbers: book.numbers))
        let at = try #require(SubjectHeadings.all.firstIndex(of: "human-computer interaction"))
        let other = try #require(SubjectHeadings.all.firstIndex(of: "typography"))
        // As near as can be to one heading, and further from the other than from any.
        func near(_ n: Int) -> [Float] { SubjectHeadings.all.indices.map { $0 == n ? 1 : $0 == at || $0 == other ? -1 : 0 } + [0] }
        #expect(Self.headings.isAbout("human-computer interaction", subjects: book.subjects, numbers: book.numbers, vector: near(at)))
        // The number alone is not enough: what the book says must agree.
        #expect(!Self.headings.isAbout("human-computer interaction", subjects: book.subjects, numbers: book.numbers, vector: near(other)))
    }

    /// Catches a name taken for a heading it is only a little like, and a wide one asked about.
    @Test func aTopicIsNamedOnlyByAHeadingItIsSurelyLike() throws {
        let headings = Self.headings, at = try #require(SubjectHeadings.all.firstIndex(of: "architecture"))
        let wide = try #require(SubjectHeadings.all.firstIndex(of: "design"))
        func like(_ n: Int, _ share: Float) -> [Float] {
            var vector = [Float](repeating: 0, count: SubjectHeadings.all.count + 1)
            (vector[n], vector[vector.count - 1]) = (share, (1 - share * share).squareRoot())
            return vector
        }
        #expect(headings.naming([like(at, 0.8)]) == ["architecture"])
        #expect(headings.naming([like(at, 0.7)]).isEmpty)
        #expect(headings.naming([like(wide, 1)]).isEmpty)
        #expect(SubjectHeadings.parts(of: "03 Αρχαιότητα & Αρχαιολογία") == ["αρχαιότητα", "αρχαιολογία", "αρχαιότητα & αρχαιολογία"])
    }

    /// Catches a book on computers filed under "Computer architecture" in a window of buildings.
    @Test func aBookIsOfAHeadingByItsSubjectsAndItsMeaning() throws {
        let headings = Self.headings
        let own = try #require(SubjectHeadings.all.firstIndex(of: "architecture")), other = try #require(SubjectHeadings.all.firstIndex(of: "computer science"))
        let buildings = headings.vectors[own], computers = headings.vectors[other]
        #expect(headings.isAbout("architecture", subjects: ["Architecture", "Modern Architecture"], vector: buildings))
        #expect(!headings.isAbout("architecture", subjects: ["Computer architecture", "Computers", "Logic design"], vector: computers))
        #expect(!headings.isAbout("architecture", subjects: ["Travel", "Rome", "Italy", "Guidebooks"], vector: buildings))
    }

    /// Catches a shelf of decorative patterns whose window is full of pattern recognition, dress patterns and software.
    @Test func aSubjectWithTheWordInAnotherSenseIsNotOfTheHeading() {
        let others = [["Pattern recognition systems", "Pattern perception"], ["Software patterns", "Java"], ["Dressmaking, pattern design", "Pattern design"]]
        #expect(others.allSatisfy { !SubjectHeadings.isFiled(under: "pattern", $0) })
        #expect(SubjectHeadings.isFiled(under: "pattern", ["Repetitive patterns (Decorative arts)", "Textile fabrics"]))
        #expect(!SubjectHeadings.isFiled(under: "architecture", ["Computer architecture", "Parallel processing"]))
        #expect(SubjectHeadings.isFiled(under: "architecture", ["Landscape architecture", "Gardens"]))
    }

    /// One book like another by `likeness`, as the model would have them.
    private static func meaning(_ likeness: Float) -> [Float] { [likeness, (1 - likeness * likeness).squareRoot()] }

    /// Catches a "no" that takes one book, and leaves the ten others of the same mistake; or one that empties the window.
    @Test func aNoTakesTheBooksLikeItAndNoOthers() {
        func one(_ title: String, _ likeness: Float) -> WindowJudge.Evidence {
            .init(book: Self.book(title, author: title, courses: 90), mentions: [], vote: TopicVote(shares: [:], closeness: 0.7), isOfHeading: true,
                  about: title, vector: Self.meaning(likeness))
        }
        let books = [one("Statistical Recognition", 1), one("Neural Recognition", 0.8), one("Ornament", 0.7)]
        let taught = TopicLessons().refusing(books[0].book, about: books[0].about)
        let refused = RefusedBooks(taught.refused, vectors: ["Statistical Recognition": Self.meaning(1)])
        #expect(Self.judge.window("Type", of: books).count == 3)
        #expect(Self.judge.window("Type", of: books, without: refused).map(\.title) == ["Ornament"])
    }

    /// Catches a refused book that comes back under another entry, on a Mac without the model.
    @Test func aRefusedBookStaysOutUnderAnotherEntry() {
        let again = Self.evidence("On Weaving", by: "Loomer, Ann", citedIn: [1, 2, 3], votes: ["Looms": 0.9])
        let refused = RefusedBooks(TopicLessons().refusing(Self.book("Weaving", author: "Ann Loomer"), about: "").refused, vectors: [:])
        #expect(Self.judge.window("Looms", of: [again]).count == 1)
        #expect(Self.judge.window("Looms", of: [again], without: refused).isEmpty)
    }

    /// Catches lessons that are lost when their topic is renamed, or that wipe out those of the topic it is merged into.
    @Test func aRenamedTopicKeepsItsLessons() {
        let loom = TopicLessons().refusing(Self.book("Loom"), about: ""), type = TopicLessons().refusing(Self.book("Type"), about: "").asking(with: ["ornament"])
        let taught = ["Looms": loom, "Type": type].renaming("Looms", to: "Type")
        #expect(Set(taught["Type"]?.refused.map(\.book.title) ?? []) == ["Loom", "Type"] && taught["Type"]?.words == ["ornament"])
        #expect(["Looms": loom].renaming("Looms", to: "Weaving")["Weaving"] == loom)
    }

    /// Every heading a direction of its own.
    private static let headings = SubjectHeadings(vectors: SubjectHeadings.all.indices.map { n in
        (0...SubjectHeadings.all.count).map { $0 == n ? 1 : 0 }
    })

    /// Catches a bare strip beside or under the photograph, in any shape of window.
    @Test(arguments: [CGSize(width: 1973, height: 1033), CGSize(width: 900, height: 1000), CGSize(width: 3000, height: 800), CGSize(width: 700, height: 500)])
    func theShopFillsTheRoom(room: CGSize) {
        let (scale, origin) = WindowPlace.filling(room), picture = WindowPlace.picture
        #expect(origin.x + picture.minX * scale <= 0.001 && origin.x + picture.maxX * scale >= room.width - 0.001)
        #expect(origin.y + picture.minY * scale <= 0.001 && origin.y + picture.maxY * scale >= room.height - 0.001)
    }

    @Test func whatIsCitedAndTaughtMostStandsFirstAndOnlyOnce() {
        let votes = ["Looms": 0.9]
        let books = [Self.evidence("Weaving", by: "Ann Loomer", citedIn: [1, 2], votes: votes),
                     Self.evidence("Threads", by: "B. Spinner", citedIn: [1, 2], votes: votes, courses: 40),
                     Self.evidence("On Weaving", by: "Loomer, Ann", citedIn: [1, 2, 3], votes: votes, courses: 90)]
        #expect(Self.judge.window("Looms", of: books).map(\.title) == ["On Weaving", "Threads"])
    }

    @Test func aBookOfTwoAuthorsStandsOnceUnderEither() {
        let book = Self.book("The Function of Ornament", author: "Farshid Moussavi and Michael Kubo")
        #expect(book.isSameWork(as: Self.book("The function of ornament", author: "Michael Kubo")))
        #expect(!book.isSameWork(as: Self.book("The function of ornament", author: "Ann Other")))
        #expect(!book.isSameWork(as: Self.book("Ornament", author: "Michael Kubo")))
    }

    @Test func withoutAModelTheTitleAndTheCitingBooksMustAgree() {
        let agreed = Self.evidence("Weaving in Peru", citedIn: [1, 2, 5], votes: nil)
        let cited = Self.evidence("Modern Type", citedIn: [1, 2, 5], votes: nil)
        #expect(Self.judge.window("Looms", of: [agreed, cited]).map(\.title) == ["Weaving in Peru"])
    }

    @Test func everyBookComesOnceBeforeAnyComesAgain() {
        let letters = "ABCDEFGHIJKLMNOPQRST".map { String(repeating: $0, count: 3) }  // shorter words do not tell two works apart
        let books = letters.prefix(9).map { Self.book("Book \($0)") }, scans = letters.map { Self.book("Scan \($0)") }
        var seen: [WindowBook] = [], shown: [String] = []
        let first = WindowPlan(toBuy: books, scans: scans, seen: [])
        repeat {
            let plan = WindowPlan(toBuy: books, scans: scans, seen: seen)
            shown += plan.books.map(\.title)
            #expect(plan.hero != nil && plan.waiting == 29 - shown.count)
            seen = plan.seen(after: seen)
        } while !seen.isEmpty && shown.count < 100
        #expect(shown.sorted() == (books + scans).map(\.title).sorted())
        #expect(first.hero?.title == "Book AAA" && first.shelf.count == 6 && first.free.count == 6)
    }

    @Test func theFreeBooksComeAgainInTurnWhileOthersAreStillNew() {
        // Two rings emptied the cart for good, with dozens of books still to buy.
        let letters = "ABCDEFGHIJKLMNOPQRSTUV".map { String(repeating: $0, count: 3) }
        let books = letters.map { Self.book("Book \($0)") }, scans = letters.prefix(8).map { Self.book("Scan \($0)") }
        let first = WindowPlan(toBuy: books, scans: scans, seen: [])
        let second = WindowPlan(toBuy: books, scans: scans, seen: first.seen(after: []))
        let seen = second.seen(after: first.seen(after: [])), third = WindowPlan(toBuy: books, scans: scans, seen: seen)
        #expect(second.free == Array(scans[6...]))
        // Those that were away longest come first, and what waits is only what was not seen.
        #expect(third.free == Array(scans.prefix(6)) && third.waiting == 1 && !third.isAgain)
        let fourth = WindowPlan(toBuy: books, scans: scans, seen: third.seen(after: seen))
        #expect(fourth.free.prefix(2) == scans[6...])
    }

    @Test func theArchiveIsAskedAboutEveryWordByItself() throws {
        // Together, the shipping registers under "type" left no room for the books on typography.
        let asked = InternetArchive.questions(about: ["typography", "type"], on: .now).map { $0.absoluteString.removingPercentEncoding ?? "" }
        #expect(asked.count == 2)
        #expect(asked.first?.contains("typography") == true && asked.first?.contains("\"type\"") == false && asked.last?.contains("\"type\"") == true)
    }

    @Test func aFreeBookFoundLaterDoesNotEmptyTheCart() {
        // The cart is in its second round when an update in the background finds one more.
        let books = "ABCDEFGHIJ".map { Self.book("Book \(String(repeating: $0, count: 3))") }
        let scans = "ABCDEF".map { Self.book("Scan \(String(repeating: $0, count: 3))") }, late = Self.book("Scan ZZZ")
        let plan = WindowPlan(toBuy: books, scans: [late] + scans, seen: Array(books.prefix(7)) + scans, standing: Array(books.suffix(3)) + scans)
        #expect(plan.free == scans && plan.waiting == 1)
    }

    @Test func whatPeoplePutInTheArchiveByThemselvesIsNotOfferedAsFree() {
        // A translation of 1995 stands there as a book of 1928.
        let asked = InternetArchive.questions(about: ["typography"], on: .now).first?.absoluteString.removingPercentEncoding ?? ""
        #expect(asked.contains("opensource") && asked.contains("folkscanomy"))
    }

    @Test func aCopyOfABookThatWasSeenDoesNotComeAfterIt() {
        let work = Self.book("Leadless Decorative Tiles: a history"), copy = Self.book("Leadless decorative tiles"), other = Self.book("Roman Pavements")
        let first = WindowPlan(toBuy: [work], scans: [copy] + "ABCDEFG".map { Self.book("Scan \(String(repeating: $0, count: 3))") } + [other], seen: [])
        #expect(first.waiting == 2)
        #expect(WindowPlan(toBuy: [work], scans: [copy, other], seen: first.seen(after: [])).books.map(\.title) == ["Roman Pavements"])
    }

    @Test func aBookThatWasSeenDoesNotComeBackUnderAnotherEntry() {
        let seen = Self.book("The function of ornament", author: "Michael Kubo"), new = Self.book("Roman Pavements")
        let again = Self.book("The Function of Ornament", author: "Farshid Moussavi and Michael Kubo")
        #expect(WindowPlan(toBuy: [again, new], scans: [], seen: [seen]).books == [new])
    }

    @Test func aRoundThatBeginsAgainGoesOnToTheRest() {
        // Some that were seen are not found today: what is left was seen, all of it.
        let books = "ABCDEFGHIJK".map { Self.book("Book \(String(repeating: $0, count: 3))") }, gone = Self.book("Not Found Today")
        let first = WindowPlan(toBuy: books, scans: [], seen: books + [gone])
        #expect(first.isAgain && first.books == Array(books.prefix(7)))
        #expect(WindowPlan(toBuy: books, scans: [], seen: first.seen(after: books + [gone])).books == Array(books.dropFirst(7)))
    }

    @Test func booksInTheWindowKeepTheirPlacesWhenBetterOnesAreFound() {
        let known = "ABCD".map { Self.book("Book \(String(repeating: $0, count: 3))") }, better = "EFGHIJ".map { Self.book("Book \(String(repeating: $0, count: 3))") }
        let plan = WindowPlan(toBuy: better + known, scans: [], seen: [], standing: known)
        #expect(plan.books == known + better.prefix(3) && plan.waiting == 3)
    }

    @Test func aBookPutAwayGivesItsPlaceToOneThatWaits() {
        let books = "ABCDEFGHI".map { Self.book("Book \(String(repeating: $0, count: 3))") }
        let seen = Array(books.prefix(1)), without = books.filter { $0.title != "Book CCC" }
        #expect(WindowPlan(toBuy: without, scans: [], seen: seen).books == [books[1]] + books[3...])
    }

    @Test func aBookInTheWindowDoesNotStandInTheCartToo() {
        let wanted = Self.book("Leadless Decorative Tiles: a history"), other = Self.book("Roman Pavements")
        let plan = WindowPlan(toBuy: [wanted], scans: [Self.book("Leadless decorative tiles"), other], seen: [])
        #expect(plan.free.map(\.title) == ["Roman Pavements"])
    }

    @Test func aDownloadedBookLeavesTheCartAndItsPlaceStaysEmpty() {
        let letters = "ABCDEFGHIJ".map { String(repeating: $0, count: 3) }
        let books = letters.map { Self.book("Book \($0)") }, scans = letters.map { Self.book("Scan \($0)") }
        let first = WindowPlan(toBuy: books, scans: scans, seen: [])
        let plan = WindowPlan(toBuy: books, scans: scans, seen: [], standing: first.places, brought: [scans[2]])
        #expect(plan.free == [0, 1, 3, 4, 5].map { scans[$0] })
        #expect(plan.hero == first.hero && plan.shelf == first.shelf && plan.waiting == first.waiting)
        // The window is asked again at every change, with what stood in it last; also after an update has found the book in the library.
        #expect(WindowPlan(toBuy: books, scans: scans, seen: [], standing: plan.places, brought: [scans[2]]) == plan)
        let without = scans.filter { $0 != scans[2] }
        #expect(WindowPlan(toBuy: books, scans: without, seen: [], standing: plan.places, brought: [scans[2]]).free == plan.free)
        // The bell fills the cart, and never with that one again.
        let next = WindowPlan(toBuy: books, scans: scans, seen: plan.seen(after: []), brought: [scans[2]])
        #expect(next.free == Array(scans[6...]))
        // Put back, it stands where it was.
        #expect(WindowPlan(toBuy: books, scans: scans, seen: [], standing: plan.places).free.contains(scans[2]))
    }

    @Test func aBookDownloadedFromTheListTakesNoOtherOutOfTheCart() {
        // It stood behind the glass under another entry; the cart is full, and keeps its six.
        let books = "ABCDEFGHIJ".map { Self.book("Book \(String(repeating: $0, count: 3))", author: "A. Writer") }
        let scans = "ABCDEF".map { Self.book("Scan \(String(repeating: $0, count: 3))") }
        let first = WindowPlan(toBuy: books, scans: scans, seen: []), copy = Self.book("Book BBB: a scan", author: "Writer, A.")
        let plan = WindowPlan(toBuy: books, scans: scans, seen: [], standing: first.places, brought: [copy])
        #expect(!plan.books.contains(books[1]) && plan.free == scans)
    }

    @Test func aTopicWithFreeBooksAloneIsNotFilledAgainByADownload() {
        let scans = "ABCDEFGHIJKLMNOP".map { Self.book("Scan \(String(repeating: $0, count: 3))") }
        let first = WindowPlan(toBuy: [], scans: scans, seen: [])
        let plan = WindowPlan(toBuy: [], scans: scans, seen: [], standing: first.places, brought: [scans[0], scans[9]])
        #expect(Set(plan.books) == Set(first.books).subtracting([scans[0], scans[9]]) && plan.waiting == 3)
    }

    @Test func aTitleIsNotCutAtAShortenedWord() {
        #expect(Self.book("Materials for the study of the mosaics of St. Sophia at Istanbul").mainTitle.hasSuffix("Istanbul"))
        #expect(Self.book("The mosaics of Norman Sicily. With plates").mainTitle == "The mosaics of Norman Sicily")
    }

    @Test func aCatalogueIsAskedByHeadingAndNotByLooseWords() throws {
        let address = try #require(OpenLibrary.search(about: ["mosaics"], by: .taught))
        let query = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
        #expect(query == "(subject_key:(\"mosaic\" OR \"mosaics\") OR (title:(\"mosaic\" OR \"mosaics\") AND subject:(\"mosaic\" OR \"mosaics\"))) AND osp_count:[5 TO *]")
    }

    @Test func storiesAndBooksWithoutAnAuthorStayOut() throws {
        let answer = Data("""
        {"docs": [
          {"key": "/works/1", "title": "Mosaics of Italy", "author_name": ["A. Writer"], "first_publish_year": 1950, "osp_count": 4,
           "subject": ["Mosaics"], "isbn": ["9780819530127"], "cover_i": 7},
          {"key": "/works/2", "title": "Mosaics", "subject": ["Mosaics"]},
          {"key": "/works/3", "title": "The Roman Mosaic", "author_name": ["B. Teller"], "subject": ["Mosaics", "Historical fiction"]}
        ]}
        """.utf8)
        let found = try OpenLibrary.books(in: answer)
        #expect(found.map(\.book.id) == ["/works/1"])
        #expect(found.first?.book.cover == 7 && found.first?.book.courses == 4 && found.first?.isbns == ["9780819530127"])
    }

    @Test func theArchiveWritesOneFieldInManyWays() throws {
        let answer = Data("""
        {"response": {"docs": [
          {"identifier": "romanobritish00morg", "title": "Romano-British mosaic pavements", "creator": "Morgan, Thomas, 1819-1892", "year": 1886,
           "subject": "Pavements, Roman"},
          {"identifier": "churchaltar", "title": ["Church decoration", "x"], "creator": ["Parker, J. H. (John Henry)", "B"], "year": "1876"},
          {"identifier": "../etc", "title": "Roman decoration", "creator": "X"}
        ]}}
        """.utf8)
        let found = try InternetArchive.books(in: answer)
        #expect(found.map(\.book.scan) == ["romanobritish00morg", "churchaltar"])
        #expect(found.map(\.book.byline) == ["Morgan, Thomas · 1886", "Parker, J. H. · 1876"])
    }

    /// Catches one badly filled entry, which anyone can upload, that empties the whole cart.
    @Test func aBrokenEntryDoesNotSpoilTheOthers() throws {
        let scans = Data("""
        {"response": {"docs": [{"identifier": "untitled"}, {"identifier": "odd", "title": {"x": 1}, "creator": "A"},
                               {"identifier": "good", "title": "Roman pavements", "creator": "Morgan, Thomas"}]}}
        """.utf8)
        #expect(try InternetArchive.books(in: scans).map(\.book.id) == ["good"])
        let works = Data("""
        {"docs": [{"key": "/works/1"}, {"key": "/works/2", "title": "Mosaics of Italy", "author_name": ["A. Writer"]}]}
        """.utf8)
        #expect(try OpenLibrary.books(in: works).map(\.book.id) == ["/works/2"])
    }

    @Test func onlyBooksWhoseRightsEndedAreAskedForFree() {
        #expect(InternetArchive.latestFreeYear(on: Self.day(2026, 12, 28)) == 1930)
        #expect(InternetArchive.latestFreeYear(on: Self.day(2027, 1, 2)) == 1931)
    }

    @Test func nothingGoesOutWhileTheInternetIsSwitchedOff() async throws {
        let web = OpenWeb(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let address = try #require(OpenLibrary.search(about: ["mosaics"], by: .taught))
        web.open()
        web.close()
        await #expect(throws: OpenWeb.Failure.self) { try await web.data(at: address) }
    }

    @Test func aCoverOfBareClothGivesWayToOneWithTheTitle() throws {
        func cover(titled: Bool) throws -> CGImage {
            let context = try #require(CGContext(data: nil, width: 180, height: 260, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                                                 bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.setFillColor(gray: 0.3, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 180, height: 260))
            context.setFillColor(gray: 0.9, alpha: 1)
            // A pale edge is the table under the book, not a title.
            context.fill(titled ? CGRect(x: 40, y: 170, width: 100, height: 20) : CGRect(x: 0, y: 0, width: 8, height: 260))
            return try #require(context.makeImage())
        }
        #expect(try CoverPicture.isPlain(cover(titled: false)))
        #expect(try !CoverPicture.isPlain(cover(titled: true)))
    }

    @Test func aDownloadComesFromTheArchiveAlone() throws {
        let own = ["https://archive.org/download/a/a.pdf", "https://ia800201.us.archive.org/1/a.pdf"]
        let other = ["http://archive.org/a.pdf", "https://archive.org.evil.com/a.pdf", "https://evilarchive.org/a.pdf", "https://evil.com%2F.archive.org/a.pdf", "file:///etc/passwd"]
        #expect(own.allSatisfy { InternetArchive.isOwn(URL(string: $0)!) })
        #expect(!other.contains { InternetArchive.isOwn(URL(string: $0)!) })
    }

    @Test func theScanWithItsTextIsTaken() throws {
        let files = Data("""
        {"result": [{"name": "a_bw.pdf", "format": "Grayscale PDF", "size": "9"}, {"name": "a.pdf", "format": "Text PDF", "size": "12"},
                    {"name": "a.djvu", "format": "DjVu"}]}
        """.utf8)
        #expect(try InternetArchive.pdf(in: files) == .init(name: "a.pdf", format: "Text PDF", size: "12"))
    }

    /// The disk counts bytes: ninety Chinese signs are more of them than a name may have.
    @Test func aLongTitleStillMakesAFileName() {
        let name = Self.book(String(repeating: "書", count: 110), author: "李, 明", year: "1911").fileName
        #expect(name.utf8.count <= 255 && name.hasSuffix(".pdf") && name.hasPrefix("李"))
    }

    @Test func aTitleCannotLeadTheFileElsewhere() {
        let book = Self.book("../../Library/Looms: a history", author: "Barlow, Alfred", year: "1879")
        #expect(!book.fileName.contains("/") && !book.fileName.contains(":"))
        #expect(book.fileName.hasSuffix("(1879).pdf"))
        #expect(Self.book("Weaving", author: "Barlow, Alfred", year: "1879").fileName == "Barlow, Weaving (1879).pdf")
    }

    @Test func aTopicIsAskedForByTheWordsThatTellItApart() {
        let copies = Array(repeating: TopicWords.Title(text: "The Irregular Photographic Loom", topic: "Looms"), count: 7)
        let looms = ["Weaving Mosaics Design", "Hand Weaving Mosaics Design", "Weaving of Mosaics"].map { TopicWords.Title(text: $0, topic: "Looms") }
        let words = TopicWords(copies + looms + (0..<9).map { .init(text: "Design \($0) Poster \("abcdefghi".dropFirst($0).prefix(1))", topic: "Type") })
        // Seven copies of one book are one book, and the word is as the titles write it.
        #expect(words.telling("Looms") == ["mosaics", "weaving"])
        #expect(words.defining("Looms") == [])
        #expect(words.defining("Type") == [])
    }

    /// "Capital" is not "Wage-labor and capital", nor a volume of itself, and another author's book is another book.
    @Test func aFreeCopyIsOfTheSameWork() {
        func scan(_ title: String, _ author: String) -> WindowBook { WindowBook(id: title, title: title, author: author, year: "1906", scan: title) }
        let capital = Self.book("Capital: A Critique of Political Economy", author: "Marx, Karl")
        let art = Self.book("Primitive Art", author: "Franz Boas"), ulysses = Self.book("Ulysses", author: "Joyce, James")
        let scans = [scan("Wage-labor and capital", "Marx, Karl"), scan("Capital - Vol. 2", "Karl Marx"), scan("Primitive art", "Adam, Leonhard"),
                     scan("Capital; a critique of political economy", "Marx, Karl"), scan("Primitive Art Ed. 1st", "Boas, Franz")]
        let copies = FreeCopies.copies(of: [capital, art, ulysses], among: scans)
        #expect(copies[capital.id]?.title == "Capital; a critique of political economy")
        #expect(copies[art.id]?.title == "Primitive Art Ed. 1st")
        #expect(copies[ulysses.id] == nil)
    }

    /// Books with nobody's name on them would bring anything with the same title.
    @Test func manyBooksAreAskedAboutInOneQuestion() throws {
        let books = (0..<45).map { Self.book("Title \($0)", author: $0 == 3 ? "" : "Writer, A.") }
        let questions = FreeCopies.questions(about: books, on: Self.day(2026, 12, 29))
        #expect(questions.count == 3)
        let first = try #require(questions.first.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems?.first?.value })
        #expect(first.contains("\"Title 2\"") && !first.contains("\"Title 3\"") && first.contains("TO 1930]"))
        #expect(questions.allSatisfy { $0.isSafe(on: OpenWeb.bookHosts) })
    }
}
