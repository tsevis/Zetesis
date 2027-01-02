import Foundation
import Testing

@Suite struct WorkFinderTests {
    private static func work(_ title: String, _ author: String, kind: FoundWork.Kind = .book, doi: String = "", id: String? = nil) -> FoundWork {
        FoundWork(id: id ?? title + author, kind: kind, title: title, author: author, year: "", doi: doi, source: .openAlex)
    }

    private static func field(_ name: String, of address: URL?) -> String? {
        address.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?.first { $0.name == name }?.value
    }

    /// "NOT", a bar or a colon in what is typed would ask the catalogues something else, or nothing.
    @Test func whatIsTypedIsOnlyWords() {
        let question = WorkQuestion("  mosaics NOT (Rome) | title:\"x\", -glass ", in: .topic)
        #expect(Self.field("q", of: question.openLibrary) == "mosaics not rome title x glass")
        #expect(Self.field("filter", of: question.openAlex) == "title_and_abstract.search:mosaics not rome title x glass")
        #expect(WorkQuestion(" ?! ", in: .title).openLibrary == nil)
        #expect(WorkQuestion(" ?! ", in: .title).openAlex == nil)
    }

    /// OpenAlex takes the words of a name from any of a paper's authors unless they are one phrase.
    @Test func anAuthorIsOnePerson() {
        let question = WorkQuestion("Alejo Hausner", in: .author)
        #expect(Self.field("author", of: question.openLibrary) == "alejo hausner")
        #expect(Self.field("filter", of: question.openAlex) == "raw_author_name.search:\"alejo hausner\"~1")
    }

    private static let books = Data(#"""
        {"docs": [{"key": "/works/OL1W", "title": "Byzantine mosaics", "author_name": ["Peter Meyer"], "first_publish_year": 1952, "isbn": ["9780892410187"], "ebook_access": "public"},
                  {"key": "/works/OL2W", "title": "Byzantine mosaics", "author_name": ["Meyer, Peter"], "ebook_access": "no_ebook"}, {"key": 5}]}
        """#.utf8)
    private static let papers = Data(#"""
        {"meta": {"count": 3}, "results": [
          {"id": "https://openalex.org/W1", "title": "Simulating decorative mosaics", "doi": "https://doi.org/10.1145/383259.383327", "type": "conference-paper", "publication_year": 2001,
           "authorships": [{"author": {"display_name": "Alejo Hausner"}}], "open_access": {"is_oa": true}},
          {"id": "https://openalex.org/W2", "title": "Byzantine Mosaics", "type": "book", "authorships": [{"author": {"display_name": "Peter Meyer"}}]},
          {"id": "https://openalex.org/W3", "title": "Mosaic Handbook", "type": "book", "authorships": [{"author": {"display_name": "Ann Other"}}]}]}
        """#.utf8)

    @Test func aBookOfTwoCataloguesComesOnce() async {
        let answer = await WorkFinder { $0.host() == OpenAlex.host ? Self.papers : Self.books }.look(for: WorkQuestion("mosaics", in: .topic))
        #expect(answer.books.map(\.id) == ["/works/OL1W", "W3"])
        #expect(answer.books.first.map { [$0.year, $0.isbn, "\($0.isFree)"] } == ["1952", "9780892410187", "true"])
        #expect(answer.papers.map(\.doi) == ["10.1145/383259.383327"])
        #expect(answer.papers.first?.isFree == true)
        #expect(answer.troubles.isEmpty)
    }

    @Test func aCatalogueThatFailsIsNamedAndTheOtherAnswers() async {
        let answer = await WorkFinder { address in
            guard address.host() == OpenAlex.host else { throw URLError(.timedOut) }
            return Self.papers
        }.look(for: WorkQuestion("mosaics", in: .topic))
        #expect(answer.papers.count == 1)
        #expect(answer.troubles.count == 1 && answer.troubles[0].hasPrefix("Open Library"))
    }

    @Test func theLibraryKnowsItsOwnAndNoOther() {
        let own = OwnWorks([(1, Self.work("The Visual Display of Quantitative Information", "Tufte, Edward R.")),
                            (2, Self.work("Simulating Mosaics", "Hausner", kind: .paper, doi: "10.1/a")),
                            (3, Self.work("Digital Mosaics", "Battiato; Di Blasi", kind: .paper)), (4, Self.work("Mosaics", ""))])
        #expect(own.book(of: Self.work("The Visual Display of Quantitative Information: Second Edition", "Edward R. Tufte")) == 1)
        #expect(own.book(of: Self.work("Renamed since", "A. Hausner", kind: .paper, doi: "10.1/a")) == 2)
        #expect(own.book(of: Self.work("Digital mosaics", "Sebastiano Battiato, Gianpiero Di Blasi", kind: .paper)) == 3)
        // Longer titles and namesakes are other papers, and a title of one word without an author says nothing.
        #expect(own.book(of: Self.work("Digital Mosaics in Hardware", "Battiato", kind: .paper)) == nil)
        #expect(own.book(of: Self.work("Digital Mosaics", "Someone Else", kind: .paper)) == nil)
        #expect(own.book(of: Self.work("Mosaics", "Someone Else")) == nil)
    }
}

@Suite struct WantTests {
    private static let day = Date(timeIntervalSinceReferenceDate: 0)
    private static let shoot = FoundWork(id: "shoot/x", kind: .paper, title: "Diffusion Mosaics", author: "Kim", year: "2024", doi: "10.1/x", source: .openAlex)
    private static let same = FoundWork(id: "W9", kind: .paper, title: "Diffusion mosaics", author: "J. Kim", year: "2024", doi: "10.1/x", source: .openAlex)

    /// The decisions of the version before must not be lost for want of the new list.
    @Test func whatAnOlderVersionKeptIsRead() throws {
        let old = Data(#"{"kinds": {"a": true}, "answers": {"shoot/x": "wanted"}}"#.utf8)
        let record = try JSONDecoder().decode(StudyRecord.self, from: old)
        #expect(record.kinds == ["a": true] && record.wants.isEmpty)
        let next = record.wanting(Self.shoot, on: Self.day).noting("for the film", on: "shoot/x")
        #expect(next.wants.map(\.note) == ["for the film"])
        #expect(try JSONDecoder().decode(StudyRecord.self, from: JSONEncoder().encode(next)) == next)
    }

    /// Found again elsewhere it is the same wish, and taking it back takes it back in the papers' room too.
    @Test func aWorkIsWantedOnceWhereverItIsFound() {
        let record = StudyRecord().answering("shoot/x", .wanted).wanting(Self.shoot, on: Self.day)
        #expect(record.wanting(Self.same, on: Self.day).wants.map(\.id) == ["shoot/x"])
        let without = record.unwanting(Self.same)
        #expect(without.wants.isEmpty && without.answers.isEmpty)
        #expect(record.answering("shoot/x", .no).wants.isEmpty)
    }

    /// Marked under two numbers in the papers' room, it came back at once under the second.
    @Test func whatIsTakenOffDoesNotComeBack() {
        let record = StudyRecord().answering("shoot/x", .wanted).answering("W9", .wanted), marked = [Self.shoot, Self.same]
        #expect(record.allWants(marked: marked).map(\.id) == ["shoot/x"])
        #expect(record.unwanting(Self.shoot, marked: marked).allWants(marked: marked).isEmpty)
        // No author and a short title: it is still itself.
        let bare = FoundWork(id: "m", kind: .paper, title: "Tiles", author: "", year: "", source: .library)
        #expect(StudyRecord().answering("m", .wanted).wanting(bare).allWants(marked: [bare]).count == 1)
    }

    /// The note on one book must not go with another of the same author.
    @Test func aLongerTitleIsAnotherWish() {
        let book = { (title: String) in FoundWork(id: title, kind: .book, title: title, author: "Philip Meggs", year: "", source: .openLibrary) }
        let record = StudyRecord().wanting(book("History of Design")).wanting(book("A History of Graphic Design"))
        #expect(record.wants.count == 2)
        #expect(record.unwanting(book("A History of Graphic Design")).wants.map(\.id) == ["History of Design"])
    }

    /// One wish that cannot be read, of a later version, must not take every other decision with it.
    @Test func aWishThatCannotBeReadIsLeftOut() throws {
        let good = try #require(String(data: JSONEncoder().encode(Want(work: Self.shoot, added: Self.day)), encoding: .utf8))
        let kept = Data(#"{"kinds": {"a": true}, "wants": [\#(good), \#(good.replacing("openAlex", with: "other"))]}"#.utf8)
        let record = try? JSONDecoder().decode(StudyRecord.self, from: kept)
        #expect(record?.kinds == ["a": true] && record?.wants.count == 1)
    }

    /// The answer of a service must not choose where the browser goes.
    @Test func aPageIsOnlyOfItsOwnCatalogue() throws {
        let answer = Data(#"{"docs": [{"key": "@evil.example/x", "title": "A"}, {"key": "/works/OL1W", "title": "B"}]}"#.utf8)
        let hosts = try OpenLibrary.works(in: answer).map { $0.page?.host() }
        #expect(hosts == [nil, "openlibrary.org"])
    }

    @Test func aBookIsCitedAsABook() {
        let book = FoundWork(id: "b", kind: .book, title: "Byzantine Mosaics", author: "Peter Meyer", year: "1952", isbn: "9780892410187", source: .openLibrary)
        let citation = PaperCitation(book)
        #expect(citation.bibtex.hasPrefix("@book{") && citation.bibtex.contains("isbn = {9780892410187}"))
        #expect(citation.text == "Peter Meyer. Byzantine Mosaics. 1952. ISBN 9780892410187")
        #expect(PaperCitation(Self.shoot).bibtex.hasPrefix("@article{"))
    }
}
