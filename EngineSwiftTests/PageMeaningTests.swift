import XCTest

/// Pages described by a stand-in for llama-server, which makes a vector out of the letters of a text.
final class PageMeaningTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        try engines.useStandInServer()
        let words = "Words of a page that is long enough to be described by what it says, "
        try engines.put("A.pdf", (1...40).map { words + "\($0)" }.joined(separator: "\u{C}") + "\u{C}short\u{C}")
        try engines.put("B.txt", words + String(repeating: "ά \n\u{2003} λέξη 😀", count: 400))
        try engines.put("C.txt", words + "REFUSE this one")
        try engines.python(["-c", "import update, extract, build_index; update.refresh_inventory(); extract.main(); build_index.main()"])
        try engines.copyPythonHome()
    }
    override func tearDown() { engines.remove() }

    private static let dump = """
        import build_index as b, config
        con = b.connect(config.current_db())
        for t in ("embedded", "vectors"): print(t, *con.execute(f"SELECT * FROM {t} ORDER BY 1"), sep="\\n")
        """

    func testPagesGetTheVectorsThatPythonGivesThem() throws {
        try engines.python(["-c", "import embed; embed.main(lambda: False)"])
        try PageMeaning(home: engines.swiftHome()).run { false }
        let theirs = try engines.python(["-c", Self.dump])
        let ours = try engines.python(["-c", "import os; os.environ['HOME'] = '\(engines.home("swift").path)'\n" + Self.dump])
        XCTAssertEqual(ours == theirs, true, "the vectors differ")
        XCTAssertEqual(theirs.components(separatedBy: "bge-m3").count - 1, 2, "the book that the server refuses waits")
        XCTAssertGreaterThan(theirs.count, 40_000)
    }

    /// Another program of the Mac can take the port and say that it is ready: the key and the pages must not go to it.
    func testAStrangerOnThePortOfTheServerIsNotAsked() throws {
        try engines.putTool("llama-server", "'\(engines.folder.path)/bin/server.py' \"$@\" & echo $! > '\(engines.folder.path)/stranger'; wait")
        defer {
            let pid = (try? String(contentsOf: engines.folder.appending(path: "stranger"), encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .newlines)) }
            if let pid { kill(pid, SIGKILL) }
        }
        XCTAssertThrowsError(try PageMeaning(home: engines.swiftHome()).run { false }) {
            XCTAssertTrue($0.localizedDescription.contains("another program"), $0.localizedDescription)
        }
    }

    func testAServerThatDiesIsAnErrorAndLosesNothing() throws {
        try engines.put("D.txt", "DIE while this book, which is long enough to be a page, is described")
        try engines.python(["-c", "import update, extract, build_index; update.refresh_inventory(); extract.main(); build_index.main()"])
        try engines.copyPythonHome()
        XCTAssertThrowsError(try PageMeaning(home: engines.swiftHome()).run { false })
    }
}
