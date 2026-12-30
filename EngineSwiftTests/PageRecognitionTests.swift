import XCTest

/// Scanned and garbled pages, read by a stand-in for the app's helper that both engines ask.
final class PageRecognitionTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        try engines.useStandInReader()
    }
    override func tearDown() { engines.remove() }

    private func inBoth(_ python: String, _ swift: () throws -> Void, line: UInt = #line) throws {
        try engines.python(["-c", python])
        try swift()
        try engines.assertSameText(line: line)
    }

    private func read() throws {
        try engines.python(["-c", "import update, extract; update.refresh_inventory(); extract.main()"])
        try engines.copyPythonHome()
    }

    private func recognise(line: UInt = #line) throws {
        try inBoth("import ocr; ocr.main(lambda: False, lambda: None)", {
            try ScanRecognition(home: engines.swiftHome())?.run(shouldStop: { false }, onBook: {})
        }, line: line)
    }

    private func note(_ key: String) throws -> String {
        try String(contentsOf: engines.data("swift").appending(path: "text/\(TwoEngines.cacheName(key)).ocr"), encoding: .utf8)
    }

    private func putScan(_ name: String, pages: Int = 5, said: String, errors: String = "", status: Int = 0) throws {
        try engines.put("\(name).pdf", "a title page with enough words\u{C}" + String(repeating: "\u{C}", count: pages - 1))
        try engines.put("\(name).pdf.info", "Title: x\nPages:          \(pages)\n")
        try engines.put("\(name).pdf.said", said)
        try engines.put("\(name).pdf.err", errors)
        try engines.put("\(name).pdf.status", "\(status)")
    }

    func testScansAreRecognisedAsPythonRecognisesThem() throws {
        // Pages out of order, an end of line that is no new line, the micro sign, too little text, and what the helper was told.
        try putScan("Plain", said: #"""
            {"page": 3, "text": " third  page \u00b5\u03b1 ", "engine": "vision"}
            {"page": 2, "text": "told: ARGS"}

            {"page": 4, "text": "x"}
            {"page": 5, "text": "one LINE two"}
            """#.replacing("LINE", with: "\u{2028}"))
        try putScan("Cut short", said: "{\"page\": 2, \"text\": \"read in time\"}\n{\"page\": 3, \"te", errors: " Vision gave up \n", status: 3)
        try putScan("Silent failure", said: "", status: 1)
        try putScan("Nonsense", said: "no page at all\n{\"page\": 2, \"text\": \"words\"}\n")
        // A title that passes for the count of pages.
        try putScan("Boast", said: "{\"page\": 2, \"text\": \"words\"}\n")
        try engines.put("Boast.pdf.info", "Title: A\nPages: 9223372036854775807\nPages: 5\n")
        // The disk writes the accents of a new name apart.
        let greek = "Ελληνικό βιβλίο".decomposedStringWithCanonicalMapping
        try putScan(greek, said: "{\"page\": 2, \"text\": \"ένα\"}\n")
        try putScan("α-synuclein", said: "{\"page\": 2, \"text\": \"told: ARGS\"}\n")
        try read()
        try recognise()
        XCTAssertEqual(try note("Plain"), #"{"state": "done"}"#)
        XCTAssertTrue(try note("Cut short").contains("Vision gave up (1 pages read)"))
        XCTAssertTrue(try note(greek).contains("pending"), "it waits for Tesseract")

        // Tesseract arrives; what failed a moment ago is not tried again.
        try engines.putTool("tesseract", "printf 'List of available languages (3):\\nell\\neng\\nosd\\n'")
        try recognise()
        XCTAssertEqual(try note(greek), #"{"state": "done"}"#)
    }

    /// Books read before there were marks, and attempts that failed long ago, lately, too often, or without their files.
    func testBooksWithOldNotesAreLookedAtAsPythonLooksAtThem() throws {
        let words = "{\"page\": 2, \"text\": \"read at last\"}\n"
        for name in ["Unmarked scan", "Unmarked text", "Long ago", "Lately", "Too often", "Without files", "No count", "Broken note"] { try putScan(name, said: words) }
        try engines.put("Unmarked text.pdf.info", "Pages: 2\n")
        try engines.put("No count.pdf.info", "Pages: many\n")
        try read()
        func failed(_ attempts: Int, _ at: Double, _ more: String = #", "files": ["NAME.pdf"], "share": 0.25"#) -> String {
            #"{"state": "failed", "error": "x"\#(more), "attempts": \#(attempts), "at": \#(at)}"#
        }
        let now = Date().timeIntervalSince1970, long = now - 13 * 3600
        let notes = ["Long ago": failed(1, long), "Lately": failed(1, now), "Too often": failed(3, long), "Without files": failed(1, long, ""), "Broken note": "{"]
        for (name, note) in notes { try engines.writeInBoth("text/\(TwoEngines.cacheName(name)).ocr", note.replacing("NAME", with: name)) }
        for name in ["Unmarked scan", "Unmarked text", "No count"] { try engines.removeInBoth("text/\(TwoEngines.cacheName(name)).ocr") }
        try recognise()
        for name in ["Unmarked scan", "Long ago", "Without files", "Broken note"] { XCTAssertEqual(try note(name), #"{"state": "done"}"#, name) }
        XCTAssertEqual(try note("Unmarked text"), #"{"state": "none"}"#)
        XCTAssertTrue(try note("Too often").contains(#""attempts": 3"#))
    }

    func testABookThatGoesOutOfReachWhileItIsReadKeepsItsPlace() throws {
        try putScan("Scan", said: "", status: 1)
        try read()
        let before = try note("Scan")
        try engines.putTool("reader", "mv \"$1\" \"$1.away\"; exit 1")
        try ScanRecognition(home: engines.swiftHome())?.run(shouldStop: { false }, onBook: { XCTFail("nothing was read") })
        XCTAssertFalse(FileManager.default.fileExists(atPath: engines.library.appending(path: "Scan.pdf").path), "the reader was asked")
        XCTAssertEqual(try note("Scan"), before)
    }

    // MARK: Garbled pages

    private static let sentence = "The culture spread along rivers where people built houses with straight walls and curved roofs"
    private static let good = Array(repeating: sentence, count: 5).joined(separator: " ")
    private static let apart = good.filter { $0 != " " }.map(String.init).joined(separator: " ")
    private static let shifted = String(String.UnicodeScalarView(good.unicodeScalars.map { $0 == " " ? $0 : Unicode.Scalar($0.value + 3)! }))

    /// again: what the helper reads on a page.
    private func putBook(_ name: String, _ pages: [String], again: (Int) -> String, status: Int = 0) throws {
        try engines.put("\(name).pdf", pages.joined(separator: "\u{C}") + "\u{C}")
        try engines.put("\(name).pdf.status", "\(status)")
        for n in 1...pages.count {
            let row = JSONValue.object(JSONObject([("page", .number(n)), ("text", .string(again(n)))]))
            try engines.put("\(name).pdf.\(n)", JSONWriter.write(row) + Data("\n".utf8))
        }
    }

    private func mend(line: UInt = #line) throws {
        try inBoth("import mend; mend.MIN_LIBRARY_PAGES = 10; mend.main(lambda: False, lambda: None)", {
            try PageMending(home: engines.swiftHome())?.run(minLibraryPages: 10, shouldStop: { false }, onBook: {})
        }, line: line)
        // The pages each engine asked for, book by book.
        let asked = try ["swift", "python"].map { try String(contentsOf: engines.home($0).appending(path: "asked"), encoding: .utf8) }
        XCTAssertEqual(asked[0], asked[1], line: line)
    }

    func testGarbledPagesAreReadAgainAsPythonReadsThem() throws {
        let good = Self.good, apart = Self.apart, shifted = Self.shifted
        try putBook("A library", Array(repeating: good, count: 40), again: { _ in good })
        try putBook("Apart", Array(repeating: apart, count: 30) + [good + " as printed"], again: { $0 == 7 ? shifted : good })
        try putBook("Shifted", Array(repeating: shifted, count: 60), again: { _ in shifted })
        try putBook("A few pages", Array(repeating: good, count: 60) + [apart, apart], again: { _ in good })
        try putBook("Lost text", Array(repeating: good + " " + shifted + " " + shifted, count: 12), again: { _ in good })
        try putBook("Cut", Array(repeating: apart, count: 12), again: { _ in good }, status: 3)
        try putBook("Two/one", Array(repeating: apart, count: 12), again: { _ in good })
        try putBook("Two/two", Array(repeating: apart, count: 12), again: { _ in good })
        try engines.put("Two/Two.md", "Words of the book that has two files of pages.\n")
        try engines.python(["-c", "import update, extract, build_index; update.refresh_inventory(); extract.main(); build_index.main()"])
        try engines.copyPythonHome()
        // Mended up to its last page, and then cut short: what is left counts, however little.
        try engines.writeInBoth("text/\(TwoEngines.cacheName("A few pages")).ocr",
                                #"{"state": "none", "mended": 0, "mend_failed": {"rule": 1, "attempts": 2, "at": 5.5, "error": "x"}}"#)
        try mend()
        XCTAssertEqual(try note("Apart"), #"{"state": "none", "mended": 1}"#)
        XCTAssertEqual(try note("A few pages"), #"{"state": "none", "mended": 1}"#)
        XCTAssertTrue(try note("Cut").contains("mend_failed"))
        let text = try String(contentsOf: engines.data("swift").appending(path: "text/\(TwoEngines.cacheName("Apart")).jsonl"), encoding: .utf8)
        XCTAssertEqual(text.components(separatedBy: good).count - 1, 5 * 0 + 30, "every page but the seventh, whose new reading is no better")
        // Judged once: nothing is asked again.
        try mend()
    }

    func testMendingStopsWhenTheReaderOfPicturesDoesNotAnswer() throws {
        try putBook("A library", Array(repeating: Self.good, count: 40), again: { _ in "" })
        for n in 1...5 { try putBook("Book \(n)", Array(repeating: Self.apart, count: 6), again: { _ in Self.good }, status: 1) }
        try engines.python(["-c", "import update, extract, build_index; update.refresh_inventory(); extract.main(); build_index.main()"])
        try engines.copyPythonHome()
        try mend()
        XCTAssertFalse(try note("Book 5").contains("mend"))
    }
}
