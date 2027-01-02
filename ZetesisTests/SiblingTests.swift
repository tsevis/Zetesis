import XCTest

/// AnaZetesis names a book by its file, title and author; the book may have moved, and the address may come from anyone.
final class SiblingTests: XCTestCase {
    private let library = URL(filePath: "/Volumes/Books", directoryHint: .isDirectory)

    private func book(_ id: Int64, _ title: String, by author: String = "Lee", file: String) -> Book {
        Book(id: id, key: "\(id)", title: title, author: author, topic: "", tags: [], autoTopic: false, files: [file],
             markdown: [], folder: nil, images: 0, pages: 100, added: .distantPast)
    }

    private func asked(_ query: String) -> Sibling.Asked? { URL(string: "zetesis://book?\(query)").flatMap(Sibling.Asked.init) }

    func testTheFileDecidesAndThenTheTitle() {
        let books = [book(1, "Lace", file: "a/Lace.pdf"), book(2, "Lace", file: "b/Lace (2).pdf"), book(3, "Lace", by: "May", file: "c.pdf")]
        XCTAssertEqual(asked("title=Lace&author=Lee&file=/Volumes/Books/b/Lace%20(2).pdf&page=7")?.find(in: books, library: library)?.id, 2)
        XCTAssertEqual(asked("title=Lace&author=May&file=/gone.pdf")?.find(in: books, library: library)?.id, 3)
        XCTAssertNil(asked("title=Gold&author=Lee")?.find(in: books, library: library))
    }

    /// AnaZetesis has a title as its file does, with two spaces for a colon.
    func testATitleReadAnotherWayIsStillItsBook() {
        let books = [book(1, "Lace: a history", by: "", file: "a.pdf")]
        XCTAssertEqual(asked("title=Lace%20%20a%20history&author=Unknown&file=/gone.pdf")?.find(in: books, library: library)?.id, 1)
    }

    func testOnlyAWholeRequestIsTaken() {
        XCTAssertEqual(asked("title=A&page=7")?.page, 7)
        XCTAssertNil(asked("title=A&page=-3")?.page)
        XCTAssertNil(asked("page=7"))
        XCTAssertNil(URL(string: "https://book?title=A").flatMap(Sibling.Asked.init))
    }

    /// The address of a page, kept in a note or another program, opens that very book: not another of the same name.
    func testTheAddressOfAPageOpensIt() throws {
        let books = [book(1, "Lace & gold?", file: "a.pdf"), book(2, "Lace & gold?", file: "b.pdf")]
        let request = try XCTUnwrap(Sibling.address(of: books[1], page: 7).flatMap(Sibling.Asked.init))
        XCTAssertEqual(request.find(in: books, library: library)?.id, 2)
        XCTAssertEqual(request.page, 7)
        XCTAssertEqual(request.find(in: [books[0]], library: library)?.id, 1, "its file was moved")
    }

    func testASearchIsAskedInOneLine() throws {
        let address = try XCTUnwrap(Sibling.search("  gold & lace\nψηφιδωτό  "))
        XCTAssertEqual(Sibling.searched(address), "gold & lace ψηφιδωτό")
        XCTAssertNil(Sibling.search(" \n"))
        XCTAssertNil(URL(string: "zetesis://book?q=gold").flatMap(Sibling.searched))
        XCTAssertEqual(URL(string: "zetesis://search?q=" + String(repeating: "a", count: 9000)).flatMap(Sibling.searched)?.count, Sibling.longestSearch)
    }

    /// As AnaZetesis writes it: its SiblingTests have the same address. Any page of the internet can open one, so it brings
    /// no title of its own: only a work that the books of this library cite can be wanted, and not one the person hid.
    func testAWorkIsWantedByItsNumberInTheReport() throws {
        func wanted(_ query: String) -> Sibling.Wanted? { URL(string: "zetesis://want?\(query)").flatMap(Sibling.Wanted.init) }
        let report = try JSONDecoder().decode(LibraryReport.self, from: Data(#"{"missing":[{"id":"jones|lace & gold","title":"Lace & Gold","author":"Jones, Owen","place":"","publisher":"Day","year":"1856","count":2,"books":[]}],"duplicates":[]}"#.utf8))
        let request = try XCTUnwrap(wanted("library=/Volumes/Books/&id=jones%7Clace%20%26%20gold"))
        XCTAssertEqual(request.find(in: report, library: library)?.title, "Lace & Gold")
        XCTAssertNil(request.find(in: report, library: URL(filePath: "/Volumes/Books 2", directoryHint: .isDirectory)))
        XCTAssertNil(request.find(in: report.visible(books: [:], hidden: ["jones|lace & gold"]), library: library))
        XCTAssertNil(wanted("library=/Volumes/Books/&id=other&title=Buy%20This")?.find(in: report, library: library))
        for bad in ["id=a", "library=/x", "library=/x&id="] { XCTAssertNil(wanted(bad), bad) }
        XCTAssertNil(URL(string: "zetesis://book?library=/x&id=a").flatMap(Sibling.Wanted.init))
    }

    func testAQuestionIsSentWhole() {
        let address = Sibling.ask(" Why & how, gold? \n")
        XCTAssertEqual(address.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems?.first?.value }, "Why & how, gold?")
        XCTAssertEqual(address?.scheme, "anazetesis")
    }

    /// As AnaZetesis reads it: its SiblingTests have the same address.
    func testBooksAreNamedByTheirNumbers() {
        XCTAssertEqual(Sibling.ask(books: [12, 7], topic: "Lace & gold", in: library)?.absoluteString, "anazetesis://books?library=/Volumes/Books/&ids=12,7&topic=Lace%20%26%20gold")
        XCTAssertEqual(Sibling.ask(books: [12], in: library)?.absoluteString, "anazetesis://books?library=/Volumes/Books/&ids=12")
        XCTAssertNil(Sibling.ask(books: [], in: library))
        XCTAssertNil(Sibling.ask(books: Array(1...Int64(Sibling.mostBooks + 1)), in: library))
    }

    func testABookKnowsTheResearchesThatQuoteIt() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        func write(version: Int) throws {
            let text = #"{"version":\#(version),"researches":[{"folder":"one","title":"Why gold?","books":[{"title":"Old name","author":"","file":"/Volumes/Books/a.pdf"}]},{"folder":"two","title":"Lace?","books":[{"title":"Lace","author":"Lee"}]}]}"#
            try Data(text.utf8).write(to: file)
        }
        try write(version: 1)
        let all = Sibling.researches(in: file)
        XCTAssertEqual(Sibling.researches(all, quoting: book(1, "Gold", file: "a.pdf"), library: library).map(\.folder), ["one"])
        XCTAssertEqual(Sibling.researches(all, quoting: book(2, "Lace", file: "b.pdf"), library: library).map(\.folder), ["two"])
        try write(version: 2)
        XCTAssertEqual(Sibling.researches(in: file), [])
    }
}
