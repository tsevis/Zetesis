import XCTest

final class IndexBuildTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
    }
    override func tearDown() { engines.remove() }

    /// Everything an index says, page text unpacked and the words of both searches with their places.
    private static let dump = #"""
        import sqlite3, sys, build_index as b, config, json
        con = b.connect(config.current_db())
        print(con.execute("PRAGMA user_version").fetchone())
        for t in ("books", "vectors", "embedded"): print(t, *con.execute(f"SELECT * FROM {t} ORDER BY 1"), sep="\n")
        print(*con.execute("SELECT id, src, page, images, unz(z) FROM pages ORDER BY id"), sep="\n")
        print(con.execute("SELECT value FROM info WHERE name = 'library'").fetchone())
        for t in ("pages_fts", "meta_fts"):
            con.execute(f"CREATE VIRTUAL TABLE temp.v_{t} USING fts5vocab(main, {t}, instance)")
            print(t, *con.execute(f"SELECT * FROM temp.v_{t} ORDER BY term, doc, col, offset"), sep="\n")
        print(*con.execute("SELECT name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY name"), sep="\n")
        """#

    private func assertSameIndex(line: UInt = #line) throws {
        let theirs = try engines.python(["-c", Self.dump])
        // The Swift engine's index, read by the Python engine from its own home.
        let ours = try engines.python(["-c", "import os; os.environ['HOME'] = '\(engines.home("swift").path)'\n" + Self.dump])
        XCTAssertEqual(ours, theirs, line: line)
        XCTAssertGreaterThan(theirs.count, 2000, "an index with something in it", line: line)
    }

    private func indexWithBoth(full: Bool = false, line: UInt = #line) throws {
        let theirs = try engines.python(["-c", "import build_index; print('=', build_index.main(\(full ? "True" : "False")), sep='', end='')"])
        let ours = try IndexBuild.run(home: engines.swiftHome(), full: full)
        XCTAssertEqual("\(ours)", theirs.components(separatedBy: "=").last, line: line)
        try assertSameIndex(line: line)
    }

    private func readBooks() throws {
        try engines.python(["-c", "import update, extract; update.refresh_inventory(); extract.main()"])
    }

    /// What the Python engine read goes to the Swift engine's home too, and leaves its index alone.
    private func shareText() throws {
        let copy = Process()
        copy.executableURL = URL(filePath: "/usr/bin/rsync")
        copy.arguments = ["-a", "--delete", engines.data("python").path + "/", engines.data("swift").path + "/"]
        try copy.run()
        copy.waitUntilExit()
        // rsync may round the time of a file, which is a part of what the index remembers.
        for file in try FileManager.default.contentsOfDirectory(atPath: engines.data("python").path + "/text") {
            var times = stat()
            stat(engines.data("python").path + "/text/" + file, &times)
            utimensat(AT_FDCWD, engines.data("swift").path + "/text/" + file, [times.st_atimespec, times.st_mtimespec], 0)
        }
    }

    private func put(_ key: String, rows: [String]) throws {
        try engines.put(key + ".pdf", "placeholder")
        try readBooks()
        let file = engines.data("python").appending(path: "text/\(TwoEngines.cacheName(key)).jsonl")
        try Data(rows.map { $0 + "\n" }.joined().utf8).write(to: file)
    }

    private func row(_ src: String, _ page: Int, _ text: String, _ images: String = "[]") -> String {
        #"{"src": "\#(src)", "page": \#(page), "text": "\#(text)", "images": \#(images)}"#
    }

    func testTheIndexIsTheOnePythonMakesFromTheFirstBuildToARebuild() throws {
        let long = String(repeating: "many words of the page ", count: 12)
        try engines.put("Τέχνη/Ιστορία της Τέχνης (Γομπρίχ).pdf", "Η αρχιτεκτονική\u{c}Ἡ Ἀρχή, ὁ λόγος\u{c}")
        try engines.put("g1.pdf", "acanthus leaves\u{c}")
        try engines.put("g1.pdf.info", "Title: Ornament &amp; Order\nAuthor: Someone")
        try engines.put("Empty.pdf", "")
        try put("Copies", rows: [row("pdf", 1, long), row("pdf", 2, "x"), row("pdf", 2, "the second file's"), row("md", 1, "dropped", #"["a/ά.png"]"#),
                                 row("md", 2, long), row("md", 9, "", #"["only picture.png"]"#), row("epub", 1, "short chapter"), row("djvu", 1, "less")])
        try put("Chapters", rows: [row("epub", 2, long), row("txt", 2, long), row("djvu", 3, "page"), row("djvu", 99999999999999, #"nul \u0000 \u2028 😀"#)])
        let topics = #"{"g1": {"topic": "Διακόσμηση", "tags": ["α", "b"], "auto": true}, "Empty": {}, "Copies": {"topic": "Art", "tags": []}, "gone": {"topic": "x"}}"#
        try engines.writeInBoth("topics.json", topics)
        try shareText()
        try indexWithBoth()
        try indexWithBoth()  // nothing to do

        // Vectors, which a rebuild must carry over for the books whose text is the same.
        let vectors = """
            import build_index as b, config
            con = b.connect(config.current_db())
            for book, stamp in con.execute("SELECT id, text_stamp FROM books").fetchall():
                con.execute("INSERT INTO embedded VALUES(?, ?, 'm')", (book, stamp)); con.execute("INSERT INTO vectors VALUES(?, x'0102')", (book << 17,))
            con.commit(); b.finish(con)
            """
        try engines.python(["-c", vectors])
        try engines.python(["-c", "import os; os.environ['HOME'] = '\(engines.home("swift").path)'\n" + vectors])
        // One book leaves, one changes its text, one its topic, one is new.
        try FileManager.default.removeItem(at: engines.library.appending(path: "Empty.pdf"))
        try engines.put("Another (Writer).pdf", "a new book\u{c}")
        try put("Copies", rows: [row("pdf", 1, "all other words, ἄλλα")])
        try engines.writeInBoth("topics.json", topics.replacingOccurrences(of: "Διακόσμηση", with: "Ύλη"))
        try shareText()
        try indexWithBoth()
        try indexWithBoth(full: true)
        let indexes = try FileManager.default.contentsOfDirectory(atPath: engines.support("swift").path).filter { $0.hasSuffix(".db") }
        XCTAssertEqual(indexes.count, 1, "the older index is deleted")
    }

    private func smallIndex() throws -> URL {
        try engines.put("A (B).pdf", "words\u{c}")
        try readBooks()
        try shareText()
        _ = try IndexBuild.run(home: engines.swiftHome(), full: false)
        let pointer = engines.support("swift").appending(path: "\(engines.id).json")
        let said = try JSONSerialization.jsonObject(with: Data(contentsOf: pointer)) as? [String: String]
        return engines.support("swift").appending(path: try XCTUnwrap(said?["db"]))
    }

    func testADamagedIndexIsRebuilt() throws {
        let index = try smallIndex()
        try Data(repeating: 7, count: 5000).write(to: index)
        XCTAssertEqual(try IndexBuild.run(home: engines.swiftHome(), full: false), 1)
    }

    /// Taken for damaged, an index that is only out of reach would be built again from the start, its books
    /// numbered anew and hours of page vectors lost.
    func testAnIndexThatCannotBeOpenedIsNotRebuilt() throws {
        let index = try smallIndex(), fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: index.path)
        XCTAssertThrowsError(try IndexBuild.run(home: engines.swiftHome(), full: false))
        XCTAssertThrowsError(try IndexBuild.run(home: engines.swiftHome(), full: true))
        XCTAssertTrue(fm.fileExists(atPath: index.path))
    }

    func testTheNewestIndexIsUsedWhenThePointerIsLost() throws {
        let index = try smallIndex(), pointer = engines.support("swift").appending(path: "\(engines.id).json")
        try FileManager.default.removeItem(at: pointer)
        try Data().write(to: engines.support("swift").appending(path: "\(engines.id)-99999999-000000.db"))  // a rebuild cut short
        XCTAssertEqual(try IndexBuild.run(home: engines.swiftHome(), full: false), 0)
        XCTAssertTrue(try String(contentsOf: pointer, encoding: .utf8).contains(index.lastPathComponent))
    }
}
