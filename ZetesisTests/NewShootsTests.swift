import Foundation
import Testing

@Suite struct NewShootsTests {
    private typealias Work = OpenAlex.Work

    private static func work(_ id: String, _ title: String, year: Int? = 2024, doi: String = "", citedBy: Int = 1, refers: [String] = []) -> Work {
        Work(id: id, title: title, year: year, doi: OpenAlex.doi(doi), citedBy: citedBy, type: "article", refers: refers, arxiv: ArXiv.number(in: doi) ?? "")
    }

    private static let seeds = [
        NewShoots.Seed(key: "a", title: "Jigsaw Image Mosaics", year: "2002", number: "10.1145/566570.566633"),
        NewShoots.Seed(key: "b", title: "Weighted Voronoi Stippling", year: "2002", number: ""),
        NewShoots.Seed(key: "c", title: "Mosaics", year: "", number: "")
    ]
    /// Two entries of the catalogue are the same paper of the library.
    private static let known = ["W1": "a", "W2": "b", "W3": "b"]

    private static func ids(_ works: [Work], titles: Set<String> = [], numbers: Set<String> = []) -> [String] {
        NewShoots.chosen(among: works, known: known, owned: NewShoots.Owned(titles: titles, numbers: numbers)).map(\.work)
    }

    @Test func aShootGrowsFromTwoDifferentPapers() {
        let works = [Self.work("X1", "On both", refers: ["W1", "W2"]), Self.work("X2", "On one, catalogued twice", refers: ["W2", "W3"]),
                     Self.work("X3", "On one", refers: ["W1", "W9"])]
        #expect(Self.ids(works) == ["X1"])
    }

    @Test func whatTheLibraryHasIsNotProposed() {
        let works = [Self.work("X1", "Digital Mosaics: A Survey", refers: ["W1", "W2"]),
                     Self.work("X2", "Renamed", doi: "10.1/ABC", refers: ["W1", "W2"]), Self.work("W1", "Itself", refers: ["W1", "W2"])]
        #expect(Self.ids(works, titles: [NewShoots.plain("digital mosaics — a survey")], numbers: ["10.1/abc"]).isEmpty)
    }

    @Test func thePreprintAndThePublishedPaperAreOneShoot() {
        let works = [Self.work("X1", "Diffusion Mosaics", year: 2023, doi: "10.48550/arxiv.2301.00001", refers: ["W1"]),
                     Self.work("X2", "Diffusion mosaics", year: 2024, doi: "10.1145/1", refers: ["W2"]),
                     Self.work("X3", "Code Drafting, Part 1", refers: ["W1", "W2"]), Self.work("X4", "Code Drafting, Part 2", refers: ["W1", "W2"])]
        let shoots = NewShoots.chosen(among: works, known: Self.known, owned: NewShoots.Owned(titles: [], numbers: []))
        #expect(shoots.count == 3)
        let merged = shoots.first { $0.title.hasPrefix("Diffusion") }
        #expect(merged?.from == ["a", "b"])
        #expect(merged?.arxiv == "2301.00001")
    }

    /// A search by title brings what only begins alike, and namesakes of another decade.
    @Test func aPaperIsKnownByItsNumberOrItsWholeTitle() {
        let found = [Self.work("W1", "Jigsaw image mosaics (reprint)", year: 2005, doi: "10.1145/566570.566633"),
                     Self.work("W2", "Weighted Voronoi stippling", year: 2002), Self.work("W4", "Weighted Voronoi stippling in hardware", year: 2002),
                     Self.work("W5", "Weighted Voronoi Stippling", year: 2019), Self.work("W6", "Mosaics", year: 1990)]
        #expect(NewShoots.known(among: found, of: Self.seeds) == ["W1": "a", "W2": "b"])
    }

    /// A comma or a bar in a title would end the filter and ask something else.
    @Test func aTitleDoesNotBreakTheQuestion() throws {
        let address = try #require(OpenAlex.titles(["Stippling, \"fast\" | exact & cheap", "Mosaics"]))
        let filter = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "filter" }?.value
        #expect(filter == "title.search:\"Stippling fast exact cheap\"|\"Mosaics\"")
        #expect(address.absoluteString.contains("&select="))
    }

    @Test func anAnswerIsReadEvenWhereItHasHoles() throws {
        let json = #"{"meta":{"count":3},"results":[{"id":"https://openalex.org/W7","title":null},{"id":"https://openalex.org/W8","title":"<i>Tiles</i> &amp; more","publication_year":2020,"doi":"https://doi.org/10.1/X","referenced_works":["https://openalex.org/W1"],"abstract_inverted_index":{"tiles":[1],"Of":[0]},"locations":[{"landing_page_url":"http://arxiv.org/abs/2001.00002v3"}],"authorships":[{"author":{"display_name":"Ann Lee"}}]}]}"#
        let page = try OpenAlex.page(Data(json.utf8))
        let work = try #require(page.works.first)
        #expect(page.works.count == 1 && page.count == 3)
        #expect((work.id, work.title, work.doi, work.refers) == ("W8", "Tiles & more", "10.1/x", ["W1"]))
        #expect((work.about, work.arxiv, work.authors) == ("Of tiles", "2001.00002", ["Ann Lee"]))
    }

    /// Two works called "Introduction" are not versions of one, and together would seem to cite two papers.
    @Test func namesakesOfOneWordAreNotOneShoot() {
        let works = [Self.work("X1", "Introduction", refers: ["W1"]), Self.work("X2", "Introduction", refers: ["W2"]),
                     Self.work("X3", "Image Quilting", refers: ["W1", "W2"])]
        #expect(Self.ids(works) == ["X3"])
    }

    /// The year goes into a subtraction, which such a number would end the app at.
    @Test func anImpossibleYearIsNoYear() throws {
        let json = #"{"meta":{"count":1},"results":[{"id":"https://openalex.org/W1","title":"Tiles","publication_year":-9223372036854775808}]}"#
        #expect(try OpenAlex.page(Data(json.utf8)).works.first?.year == nil)
    }

    /// Another site may write of arXiv in its address, next to a number of its own.
    @Test func onlyArXivGivesItsNumbers() {
        #expect(ArXiv.number(in: "https://example.org/not-arxiv/2001.00002") == nil)
        #expect(ArXiv.number(in: "http://arxiv.org/abs/2001.00002v3") == "2001.00002")
        #expect(ArXiv.number(in: "https://doi.org/10.48550/arxiv.2001.00002") == "2001.00002")
        #expect(ArXiv.number(in: "10.48550/arxiv.math/0309285") == "math/0309285")
    }

    /// The papers the whole world cites would fill every page; and a service that says no is not asked again.
    @Test func theSearchLeavesTheGiantsOutAndStopsWhenRefused() async {
        struct Refused: Error {}
        let asked = Asked()
        let search = ShootSearch { address in
            let text = address.absoluteString.removingPercentEncoding ?? ""
            await asked.add(text)
            if text.contains("filter=doi:") { return Self.answer([("W1", "Jigsaw image mosaics", "10.1145/566570.566633", 90_000)]) }
            if text.contains("title.search") { return Self.answer([("W2", "Weighted Voronoi stippling", "", 300)]) }
            throw Refused()
        }
        let answer = await search.look(for: Self.seeds, owned: NewShoots.Owned(titles: [], numbers: []), since: 2016) { _ in }
        let questions = await asked.all
        #expect(questions.filter { $0.contains("cites:") }.count == 1)
        #expect(questions.contains { $0.contains("cites:W2,") })
        #expect(answer.trouble != nil && answer.known == 2)
    }

    private actor Asked {
        private(set) var all: [String] = []
        func add(_ one: String) { all.append(one) }
    }

    private static func answer(_ works: [(id: String, title: String, doi: String, cited: Int)]) -> Data {
        let list = works.map { #"{"id":"https://openalex.org/\#($0.id)","title":"\#($0.title)","publication_year":2002,"doi":"https://doi.org/\#($0.doi)","cited_by_count":\#($0.cited)}"# }
        return Data(#"{"meta":{"count":\#(works.count)},"results":[\#(list.joined(separator: ","))]}"#.utf8)
    }

    /// What was kept of an earlier, wider search is not "just out"; what the person wants does not vanish with its year.
    @Test func onlyTheYearsOfTodayAreJustOut() {
        let years = [2018, 2022, 2023, 2026].map { (year: Int) in
            Self.work("Y\(year)", "Mosaics of the year \(year)", year: year, refers: ["W1", "W2"])
        }
        let shoots = NewShoots.chosen(among: years + [Self.work("Y0", "Mosaics of no year", year: nil, refers: ["W1", "W2"])],
                                      known: Self.known, owned: NewShoots.Owned(titles: [], numbers: []))
        #expect(shoots.count == 5)
        #expect(Set(NewShoots.justOut(shoots, thisYear: 2026) { _ in false }.map(\.work)) == ["Y2023", "Y2026"])
        #expect(Set(NewShoots.justOut(shoots, thisYear: 2026) { $0.work == "Y2018" }.map(\.work)) == ["Y2018", "Y2023", "Y2026"])
    }
}
