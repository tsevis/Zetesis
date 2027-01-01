import XCTest

/// What the library lacks and has twice, and the two questions that are answered by it.
final class LibraryReportTests: XCTestCase {
    private var engines: TwoEngines!

    private static let tufte = "Tufte, Edward R. The Visual Display of Quantitative Information. Cheshire, CT: Graphics Press, 1983."
    private static let harvard = "Tufte, E. R. (1983) The Visual Display of Quantitative Information. New York: Graphics Press."
    private static let albers = "Albers, Anni. On Weaving Cloth. Middletown: Wesleyan University Press, 1965. London: Barbara, Photography, 1999."
    private static let lupton = "12. Ellen Lupton, Graphic Design: The New Basics (New York: Princeton Architectural Press, 2008), p. 9."

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        func book(_ name: String, _ seed: Int, _ last: String, pages: Int = 24, first: String = "") throws {
            let text = (0..<pages).map { Self.prose(seed * 100 + $0) }
            try engines.put(name + ".pdf", ([first + text[0]] + text.dropFirst() + ["Notes 1999 \(last) 2001"]).joined(separator: "\u{C}") + "\u{C}")
        }
        for (n, cited) in [Self.tufte + " " + Self.albers, Self.harvard + " " + Self.lupton, Self.tufte + Self.albers, Self.tufte + Self.lupton].enumerated() {
            try book("Book of \(Self.prose(n, 2)) (Writer Name\(["ab", "cd", "ef", "gh"][n]))", n, cited, pages: 50)
        }
        // The same file twice; the same pages in another file too; another edition; a part of it; and a book that others cite.
        try book("Basel Looms (Bo Orr)", 20, "")
        try book("Copies/basel_looms_scan", 20, "")
        try book("Copies/Basel Looms [again] (Bo Orr)", 20, "scanned")
        try book("Alpha Looms (Cy Poe)", 25, "", first: "First edition. ")
        try book("Copies/Alpha Looms (Cy Poe) new", 25, "", first: "Second revised edition. ")
        try book("Gamma Looms (Di Lee)", 40, "")
        try book("Copies/scan0099", 40, "")
        try book("A chapter of looms", 20, "", pages: 9)
        try book("Graphic Design The New Basics (Ellen Lupton)", 30, Self.tufte, first: "ISBN 0-8195-3012-3 ")
        try engines.put("Notes.md", "# *Notes*\n\(Self.tufte) [link](http://a.b) 1999 2001\n")
        try engines.indexLibrary("import report; assert report.main()")
    }
    override func tearDown() { engines.remove() }

    /// Words that no language has, the same for one seed.
    private static func prose(_ seed: Int, _ count: Int = 60) -> String {
        var state = UInt64(seed + 1) &* 0x9E3779B97F4A7C15
        func next(_ range: Int) -> Int {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return Int(state % UInt64(range))
        }
        let letters = Array("abcdeghilmnoprstuv")
        return (0..<count).map { _ in String((0..<(5 + next(5))).map { _ in letters[next(letters.count)] }) }.joined(separator: " ")
    }

    func testTheReportIsTheOneThatPythonMakes() throws {
        for file in ["report.json", "citations.db"] { try FileManager.default.removeItem(at: engines.support("swift").appending(path: "\(engines.id).\(file)")) }
        let report = LibraryReport(home: try engines.swiftHome())
        XCTAssertTrue(try report.make())
        let theirs = try engines.made("report.json", by: "python")
        XCTAssertEqual(try engines.made("report.json", by: "swift"), theirs)
        for said in ["\"file\"", "\"copy\"", "\"edition\"", "\"contained\"", "The Visual Display", "\"publisher\": \"Princeton", "9780819530127"] { XCTAssertTrue(theirs.contains(said), said) }
        XCTAssertFalse(try report.make(), "made again though nothing changed")
        // What was read of each book is read by the other engine too.
        let dump = "import sqlite3, zlib, report\nprint(*((i, s, zlib.decompress(f).decode()) for i, s, f in sqlite3.connect(report.SCAN).execute('SELECT * FROM books ORDER BY id')), sep='\\n')"
        XCTAssertEqual(try engines.lookAtSwift(dump), try engines.python(["-c", dump]))
    }

    /// One such page would stop every update of the library: the time to cut it into names in every way there is grows with
    /// about the sixth power of its length. So many capitals leave room on both sides of the wait, also on a busy Mac.
    func testALongRunOfCapitalsIsReadToItsEnd() {
        let isRead = expectation(description: "the page is read")
        Thread.detachNewThread {
            XCTAssertTrue(Citation.all(in: (String(repeating: "A", count: 240) + " (London: Abcd, 1990). 1991").letters).isEmpty)
            isRead.fulfill()
        }
        wait(for: [isRead], timeout: 30)
    }

    /// Books shown to the person as ones the library lacks: a wrong one would be bought twice.
    func testTheBooksThatTheLibraryNamesAndLacksAreThoseOfPython() throws {
        let asked = """
            [{"id": "a", "title": "On weaving cloth", "author": "Anni Albers", "isbns": []}, {"id": "d", "title": "Dracula", "author": "Bram Stoker"},
             {"id": "scan0099", "title": "Unheard of cloth", "author": "Nobody Known", "taught": true}, {"id": "scan0098", "title": "Unheard of cloth here", "author": "Nobody Known ²", "taught": true},
             {"id": "i", "title": "On weaving cloth: a manual", "author": "Albers, Anni, 1899-", "isbns": ["nothing"]},
             {"id": "t", "title": "Dracula, vol. 2", "author": "Bram Stoker, Jr.", "taught": true}, {"id": "m", "title": "Looms", "author": "Museum of Looms", "taught": true},
             {"id": "n", "title": "The New Basics", "author": "E. Lupton", "isbns": ["0-8195-3012-3"], "taught": true}, {"id": "o", "title": "Basel looms", "author": "Orr, Bo", "taught": true}]
            """
        let theirs = try engines.python(["vouch.py"], input: asked)
        XCTAssertEqual(try Vouching.answer(Data(asked.utf8), home: engines.swiftHome()).map { String(decoding: $0, as: UTF8.self) }, theirs)
        XCTAssertTrue(theirs.contains("\"id\": \"a\"") && theirs.contains("\"id\": \"t\"") && !theirs.contains("\"id\": \"o\"") && theirs.contains("scan0098") && !theirs.contains("scan0099"), theirs)
    }

    /// The app may ask before the first update, when there is no folder of ours yet.
    func testBeforeTheFirstUpdateThereIsNothingToAsk() throws {
        for name in ["python", "swift"] { try FileManager.default.removeItem(at: engines.support(name)) }
        let theirs = try engines.python(["catalogue.py"], input: "[]")
        XCTAssertEqual(String(decoding: try Catalogue.step(Data("[]".utf8), home: engines.swiftHome()), as: UTF8.self), theirs)
    }

    /// The questions of both engines are the same, and so is what they keep of answers that anybody may have written.
    func testTheCatalogueIsAskedAndHeardAsInPython() throws {
        var answers = "[]", said: [String] = []
        for _ in 0..<4 {
            let theirs = try engines.python(["catalogue.py"], input: answers)
            XCTAssertEqual(String(decoding: try Catalogue.step(Data(answers.utf8), home: engines.swiftHome()), as: UTF8.self), theirs)
            XCTAssertEqual(try engines.made("catalogue.json", by: "swift"), try engines.made("catalogue.json", by: "python"))
            said.append(theirs)
            let answer = #"{"numFound": 90, "docs": [{"title": "GRAPHIC DESIGN: basics", "author_name": ["Ellen Lupton", "\ud83d x", 5], "isbn": ["0819530123", "x"], "ddc": ["741.6", "é"], "lcc": ["NC-0997.00000000.L87"]}, {"title": 5}, "x"]}"#
            let questions = try XCTUnwrap(JSONReader.read(Data(theirs.utf8)).object?["questions"]?.array).map { question in
                var question = question.object!
                question["answer"] = .string(answer)
                return JSONValue.object(question)
            }
            answers = String(decoding: JSONWriter.write(.array(questions + [.object(JSONObject([("by", .string("isbn")), ("keys", .strings(["gone"])), ("answer", .string("<html>"))]))])), as: UTF8.self)
        }
        XCTAssertTrue(said[0].contains("isbn:(9780819530127)") && said[1].contains("\"learnt\": 1"), said.joined(separator: "\n"))
    }

    /// Catches the title of a private book on its way to the internet: only the books that the app names may be asked about.
    func testOnlyTheBooksThatMayBeAskedAboutAre() throws {
        func questions(_ input: String) throws -> [JSONValue] {
            try XCTUnwrap(JSONReader.read(Catalogue.step(Data(input.utf8), home: engines.swiftHome())).object?["questions"]?.array)
        }
        let all = try questions("[]").flatMap { $0.object?["keys"]?.strings ?? [] }
        let secret = try XCTUnwrap(all.first), others = all.dropFirst()
        XCTAssertFalse(others.isEmpty)
        let named = String(decoding: JSONWriter.write(.strings(Array(others))), as: UTF8.self)
        let asked = try questions(#"{"answers": [], "books": \#(named)}"#)
        XCTAssertEqual(Set(asked.flatMap { $0.object?["keys"]?.strings ?? [] }), Set(others))
        let words = try XCTUnwrap(secret.split(separator: "/").last).lowercased().split(separator: " ").map(String.init).filter { $0.count > 7 }
        XCTAssertFalse(asked.contains { question in words.contains { question.object?["query"]?.string?.contains($0) ?? false } })
        // No book at all is not all the books: the numbers would be used before anything was asked.
        try FileManager.default.removeItem(at: engines.support("swift").appending(path: "\(engines.id).catalogue.json"))
        let none = try JSONReader.read(Catalogue.step(Data(#"{"answers": [], "books": []}"#.utf8), home: engines.swiftHome())).object
        XCTAssertEqual(none?["questions"]?.array?.count, 0)
        XCTAssertEqual(none?["ready"]?.bool, false)
    }
}
