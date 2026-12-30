import XCTest

/// The app reads an index that another program writes: the engine. These tests build one with the Python engine
/// (EngineTests/fixture_index.py), whose files EngineSwiftTests hold the app's own engine to, and read it through
/// SearchEngine, so a change to the engine's schema, compression, page numbering or accent folding that the app
/// cannot follow fails here, not silently in the app.
final class EngineIndexTests: XCTestCase {
    private static let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static let pythonCandidates = ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]

    private var folder: URL!
    private var engine: SearchEngine!
    private var books: [Int64: Book] = [:]

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "zetesis-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let database = folder.appending(path: "index.db")
        try Self.buildFixture(at: database, library: folder)
        engine = try SearchEngine(databaseURL: database, vectors: VectorStore())
        books = Dictionary(uniqueKeysWithValues: try await engine.loadBooks().map { ($0.id, $0) })
    }

    override func tearDown() {
        engine = nil
        try? FileManager.default.removeItem(at: folder)
    }

    func testBooksKeepTheirTitlesAndPageCounts() {
        XCTAssertEqual(books[1]?.title, "The Orders")
        XCTAssertEqual(books[1]?.pages, 3)
        XCTAssertEqual(books[2]?.author, "Γομπρίχ")
    }

    func testAWordFindsItsBookAndCountsItsPages() async throws {
        let outcome = try await engine.search("acanthus", books: books, averagePages: 2)
        XCTAssertEqual(outcome.hits.map(\.book.id), [1])
        XCTAssertEqual(outcome.hits.first?.pages, 2)
    }

    func testGreekWithoutAccentsFindsTheAccentedText() async throws {
        let outcome = try await engine.search("αρχιτεκτονικη", books: books, averagePages: 2)
        XCTAssertEqual(outcome.hits.map(\.book.id), [2])
    }

    func testTheAuthorFindsTheBookByItsMetadata() async throws {
        let outcome = try await engine.search("vitruvius", books: books, averagePages: 2)
        XCTAssertEqual(outcome.titleMatches.map(\.id), [1])
    }

    func testPassagesNameTheirPagesAndMarkTheWord() async throws {
        let outcome = try await engine.search("acanthus", books: books, averagePages: 2)
        let pages = try await engine.allPages(book: 1, query: outcome.query)
        XCTAssertEqual(pages.map(\.page), [2, 3])
        XCTAssertEqual(pages.first?.snippet.parts.filter(\.isMatch).map(\.text), ["acanthus"])
    }

    /// A book without a PDF opened with no search: the reader lists every page so it can be paged through.
    func testEveryPageOfABookIsListedInOrderWithItsOpening() async throws {
        let pages = try await engine.everyPage(of: 1)
        XCTAssertEqual(pages.map(\.page), [1, 2, 3])
        XCTAssertEqual(pages[1].snippet.parts.map(\.text).joined(), "The Corinthian capital is dressed with acanthus leaves.")
    }

    func testPageTextComesBackAsTheEngineStoredIt() async throws {
        let text = try await engine.pageText(rowid: PageID.range(of: 1).lowerBound + 1)
        XCTAssertEqual(text, "The Corinthian capital is dressed with acanthus leaves.")
    }

    /// The engine writes one vector per book to a file of its own, by book key.
    func testBookVectorsComeBackUnderTheirBooks() throws {
        let block = try BookVectorStore.load(folder.appending(path: "books.vectors.db"), books: Array(books.values))
        XCTAssertEqual(Set(block.ids), [1, 2])
        let query = try XCTUnwrap(VectorSearch.vector(of: 2, in: block))
        XCTAssertEqual(query.prefix(3).map { ($0 * 10).rounded() / 10 }, [0, 0.6, 0.8])
        let near = VectorSearch.nearest(query, in: [block], limit: 2)
        XCTAssertEqual(near.map(\.id), [2, 1])
        XCTAssertEqual(near[0].score, 1, accuracy: 0.02)
    }

    /// The engine writes the report for My Library as JSON, with matches marked as in the index.
    func testTheReportNamesTheMissingBookAndTheCopies() throws {
        let data = try Data(contentsOf: folder.appending(path: "books.report.json"))
        let report = try JSONDecoder().decode(LibraryReport.self, from: data)
        let tufte = try XCTUnwrap(report.missing.first)
        XCTAssertEqual(tufte.citation, "Tufte, Edward R. Envisioning Information. Cheshire, CT: Graphics Press, 1990.")
        XCTAssertEqual(tufte.count, 4)
        let mention = try XCTUnwrap(tufte.books.first)
        XCTAssertEqual(mention.page, 2)
        XCTAssertEqual(Snippet(marked: mention.passage).parts.filter(\.isMatch).map(\.text), ["Envisioning Information"])
        XCTAssertEqual(report.duplicates, [.init(kind: .text, books: [1, 2])])
    }

    /// A book in two editions is not there twice; its two copies of one edition are.
    func testEditionsAreNotOnTheRackOfDuplicates() {
        let twins = Twins(groups: [.init(kind: .copy, books: [1, 2]), .init(kind: .edition, books: [1, 2, 3])])
        XCTAssertEqual(twins.groups, [.init(kind: .copy, books: [1, 2])])
        XCTAssertNil(twins.groupOf[3])
    }

    /// "Not Duplicates" was said of all the books of a group, also when the engine gathers them otherwise afterwards.
    func testAPartOfAHiddenGroupStaysHidden() {
        var books = books
        books[3] = Book(id: 3, key: "Architecture/Third", title: "", author: "", topic: "", tags: [], autoTopic: false, files: [],
                        markdown: [], folder: nil, images: 0, pages: 1, added: .distantPast)
        let all = LibraryReport.DuplicateGroup(kind: .text, books: [1, 2, 3]), part = LibraryReport.DuplicateGroup(kind: .copy, books: [1, 2])
        let hidden: Set = [LibraryReport.key(of: all, books: books)]
        XCTAssertTrue(LibraryReport(missing: [], duplicates: [part]).visible(books: books, hidden: hidden).duplicates.isEmpty)
    }

    /// The report may name a book that has left the library since; hidden findings stay hidden after a rebuild.
    func testTheReportLeavesOutHiddenFindingsAndBooksThatLeft() {
        let title = LibraryReport.MissingBook(id: "tufte|x", title: "X", author: "", place: "", publisher: "", year: "",
                                              count: 5, books: [])
        let here = LibraryReport.DuplicateGroup(kind: .file, books: [1, 2])
        let gone = LibraryReport.DuplicateGroup(kind: .file, books: [1, 99])
        let report = LibraryReport(missing: [title], duplicates: [here, gone])
        let shown = report.visible(books: books, hidden: [])
        XCTAssertEqual(shown.missing, [title])
        XCTAssertEqual(shown.duplicates, [here])
        let hidden = report.visible(books: books, hidden: ["tufte|x", LibraryReport.key(of: here, books: books)])
        XCTAssertTrue(hidden.missing.isEmpty && hidden.duplicates.isEmpty)
    }

    private static func buildFixture(at database: URL, library: URL) throws {
        guard let python = pythonCandidates.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw NSError(domain: "EngineIndexTests", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "python3 is needed to build the index"])
        }
        let process = Process()
        process.executableURL = URL(filePath: python)
        process.arguments = [repository.appending(path: "EngineTests/fixture_index.py").path, database.path]
        process.environment = ["ZETESIS_LIBRARY": library.path, "PYTHONDONTWRITEBYTECODE": "1",
                               "HOME": NSHomeDirectory()]
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw NSError(domain: "fixture_index.py", code: Int(process.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: message])
        }
    }
}
