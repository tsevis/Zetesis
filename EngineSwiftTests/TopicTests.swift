import XCTest

/// Topics for the books: a guess of ours that differs moves a book of the person to another shelf.
final class TopicTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        let mosaic = "tesserae mortar pavement mosaic mosaics pavements emblema opus vermiculatum smalti andamento grout pebble basilica apse glass gold "
        let loom = "heddle warp weft shuttle treadle weaving selvedge looms twill satin tabby bobbin beam reed yarn spindle "
        func text(_ words: String, _ n: Int) -> String { (0..<9).map { "\(words)\(n) page \($0) of a book about \(words)" }.joined(separator: "\u{C}") }
        for n in 0..<6 { try engines.put("Shelf\(n % 2)/Mosaic \(n) (Writer).pdf", text(mosaic, n)) }
        for n in 0..<6 { try engines.put("Looms/Loom \(n) (Weaver).pdf", text(loom, n)) }
        for n in 0..<3 { try engines.put("New Mosaic \(n) (Someone).pdf", text(mosaic, n + 50)) }
        try engines.put("New Loom (Someone).pdf", text(loom, 60))
        // A word on many of the library's pages tells nothing: there must be pages about something else.
        try engines.put("Nothing known.pdf", (0..<500).map { "zzz qqq \($0)" }.joined(separator: "\u{C}"))
        try engines.put("Folder of three/a.pdf", "x")
        try engines.put("Folder of three/b.pdf", "x")
        try engines.put("Folder of three/ç.pdf", "x")
    }
    override func tearDown() { engines.remove() }

    /// The older books sorted, some by a person and some by guesses of an older rule; then the index.
    private func sortOlderBooks() throws {
        try engines.indexLibrary("""
            import json, config
            topics = {f"Shelf{n % 2}/Mosaic {n} (Writer)": {"topic": "Mosaics & Pavements", "tags": ["art, old", "Rome"], "auto": n > 3} for n in range(6)}
            topics |= {f"Looms/Loom {n} (Weaver)": {"topic": "Looms" if n else "Mosaics & Pavements", "tags": [], "auto": n % 2 == 0} for n in range(6)}
            config.TOPICS.write_text(json.dumps(topics)); build_index.main()
            """)
    }

    private func assertSameTopics(_ message: String = "", line: UInt = #line) throws {
        // Python takes the new books that meaning sorted out of a set, in any order.
        func topics(_ name: String) throws -> JSONValue { try JSONReader.read(Data(contentsOf: engines.data(name).appending(path: "topics.json"))) }
        XCTAssertEqual(try topics("swift"), try topics("python"), message, line: line)
    }

    private var topicOfNewMosaic: String? {
        get throws { try JSONReader.read(Data(contentsOf: engines.data("swift").appending(path: "topics.json"))).object?["New Mosaic 0 (Someone)"]?.object?["topic"]?.string }
    }

    func testNewBooksAreSortedByFolderAndWordsAsInPython() throws {
        try sortOlderBooks()
        try engines.python(["-c", "import classify_new; classify_new.main()"])
        try TopicGuess(home: engines.swiftHome()).sortNewBooks()
        try engines.assertSame("topics.json")
        XCTAssertEqual(try topicOfNewMosaic, "Mosaics & Pavements")
    }

    func testNewBooksAreSortedByMeaningAndOldGuessesJudgedAgainAsInPython() throws {
        try engines.useStandInServer(byWords: true)
        try sortOlderBooks()
        try engines.python(["-c", "import classify_new, book_vectors; book_vectors.main(lambda: False); classify_new.main()"])
        let home = try engines.swiftHome()
        XCTAssertEqual(try BookVectors(home: home).refreshAll { false }, 20)
        try TopicGuess(home: home).sortNewBooks()
        try assertSameTopics()
        XCTAssertEqual(try topicOfNewMosaic, "Mosaics & Pavements")
        let numbers = #"{"ready": true, "books": {"Looms/Loom 2 (Weaver)": {"dewey": ["746.14"], "congress": ["TT-0848"]}, "Looms/Loom 1 (Weaver)": {"dewey": ["746.1"], "congress": []}}}"#
        for name in ["python", "swift"] { try Data(numbers.utf8).write(to: engines.support(name).appending(path: "\(engines.id).catalogue.json")) }
        let moved = try engines.python(["-c", "import sys, classify_new; sys.stderr = open('/dev/null', 'w'); print(classify_new.reconsider(), end='')"])
        XCTAssertNotEqual(moved, "0")
        XCTAssertEqual("\(try TopicGuess(home: home).reconsider())", moved)
        try assertSameTopics("after the second judgement")
        let dump = "import sqlite3, config\nc = sqlite3.connect(config.BOOK_VECTORS)\nfor t in ('book_vectors', 'names'): print(*c.execute(f'SELECT * FROM {t} ORDER BY 1'), sep='\\n')"
        XCTAssertEqual(try engines.lookAtSwift(dump) == engines.python(["-c", dump]), true, "the vectors differ")
    }

    /// The folder is inside the person's library: a link too many or too few is theirs to find.
    func testTheFolderOfTopicsHasTheLinksThatPythonMakesAndNothingElseIsTouched() throws {
        engines.extra["ZETESIS_TOPIC_FOLDERS"] = "1"
        try sortOlderBooks()
        let folder = engines.library.appending(path: "_Topics")
        func links() throws -> [String] {
            let all = try XCTUnwrap(FileManager.default.enumerator(atPath: folder.path)).compactMap { $0 as? String }.sorted()
            return all.map { "\($0) \((try? FileManager.default.destinationOfSymbolicLink(atPath: folder.appending(path: $0).path)) ?? "-")" }
        }
        try engines.python(["make_topic_folders.py"])
        let theirs = try links()
        XCTAssertGreaterThan(theirs.count, 20)
        try FileManager.default.removeItem(at: folder)
        let home = try engines.swiftHome()
        XCTAssertTrue(try TopicFolders(home: home).fill())
        XCTAssertEqual(try links(), theirs)
        // A link that leads elsewhere is mended, and an empty folder goes.
        try FileManager.default.createDirectory(at: folder.appending(path: "Gone"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: folder.appending(path: "Gone/x").path, withDestinationPath: "../nowhere")
        XCTAssertTrue(try TopicFolders(home: home).fill())
        XCTAssertEqual(try links(), theirs)
        // Something of the person's in it: nothing is touched.
        try Data("mine".utf8).write(to: folder.appending(path: "mine.txt"))
        try FileManager.default.createSymbolicLink(atPath: folder.appending(path: "old").path, withDestinationPath: "../nowhere")
        let before = try links()
        XCTAssertFalse(try TopicFolders(home: home).fill())
        XCTAssertEqual(try links(), before)
    }
}
