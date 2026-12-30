import XCTest

final class TextReadingTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
    }
    override func tearDown() { engines.remove() }

    private func readWithPython() throws { try engines.python(["-c", "import update, extract; update.refresh_inventory(); extract.main()"]) }

    private func readWithSwift() throws {
        _ = try LibraryScan.refresh(home: engines.swiftHome(), full: false)
        _ = try TextReading.run(home: engines.swiftHome())
    }

    private func names(_ engine: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: engines.data(engine).appending(path: "text").path).sorted()
    }

    private func assertSameText(line: UInt = #line) throws {
        XCTAssertEqual(try names("swift"), try names("python"), line: line)
        for name in try names("python") { try engines.assertSame("text/\(name)", line: line) }
    }

    func testEveryKindOfBookIsReadAsPythonReadsIt() throws {
        let page = "A page with enough words to count"
        try engines.put("Scan.pdf", "cover of the book, with text\u{c}\u{c} \u{c}ab\u{c}\u{c}\(page)\u{c}")
        try engines.put("Σελίδες.pdf", "\u{1c}\u{a0} Η αρχή\u{301} \u{2003}\n\u{c}\(page)\u{2028}more\u{85}\u{c}\u{1F600}ab\u{c}")
        try engines.put("Broken letters.pdf", Data([0x61, 0xE2, 0x82, 0x62, 0xF0, 0x9F, 0x98, 0x0C, 0xC0, 0xAF, 0xED, 0xA0, 0x80, 0x41, 0xFF]))
        try engines.put("Old.djvu", "one page here\u{c}another page here\u{c}")
        try engines.put("Latin.txt", Data("Caf".utf8) + Data([0xE9, 0x20, 0x93, 0x81, 0x94, 0x0D, 0x0A]))
        try engines.put("Marked.txt", Data([0xEF, 0xBB, 0xBF]) + Data("Ελληνικά\r\nγραμμή".utf8))
        try engines.put("Marked twice.txt", "\u{FEFF}\u{FEFF}the second mark is text")
        try engines.put("Wide.txt", Data([0xFF, 0xFE]) + "Άλφα 😀".data(using: .utf16LittleEndian)! + Data([0x00, 0xD8, 0x41]))
        try engines.put("Long.txt", String(repeating: "λέξη😀 ", count: 1500) + String(repeating: " ", count: 3500) + "end")
        try engines.put("Rich.rtf", #"{\rtf1\ansi Rich text with \'e9 and \u945?.}"#)
        try engines.put("Marker.pdf", "short")
        try engines.put("Marker/Marker.md", """
            # Title\r\n<span id="page-3-1"></span>On page four ![](_page_3_Picture_1.jpeg) and <b>bold</b> a < b\u{2028}next line
            ![alt [x](not.png) ![ok](../out.png) ![up](../../../out.png) ![web](https://x.org/a.png) ![abs](/etc/a.png) ![](./dot/../b.png)
            _page_1234567_ _page_12_ <span id="page-٣-">Arabic digits</span>\u{b}_page_7_
            ![](only.png)
            _page_8_
            \(String(repeating: "A line of the book, long enough to fill chunks. γράμμα\n", count: 90))
            <unclosed ![two
            lines](split.png) end >
            """)
        try engines.python(["-c", Self.epubs])
        try readWithPython()
        try readWithSwift()
        try assertSameText()
        try engines.assertSame("metadata.json")
        let said = try String(contentsOf: engines.data("swift").appending(path: "text/\(TwoEngines.cacheName("Web")).jsonl"), encoding: .utf8)
        XCTAssertTrue(said.contains("first © chapter"), said)
    }

    /// EPUBs, good and bad, made with Python's zipfile. Some name themselves only inside.
    private static let epubs = #"""
        import os, struct, zipfile
        from pathlib import Path
        root = Path(os.environ["ZETESIS_LIBRARY"])
        def opf(title, author="", more=""):
            return f"""<?xml version='1.0'?><package xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/">
              <metadata><dc:title> </dc:title><dc:title>{title}<b>x</b>tail</dc:title><dc:creator>{author}</dc:creator><dc:creator>Second  One</dc:creator>
              <dc:subject>Art</dc:subject><dc:subject/>{more}</metadata></package>"""
        box = '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile/><rootfile full-path="O/b.opf"/></rootfiles></container>'
        def book(name, entries, pack=zipfile.ZIP_DEFLATED):
            with zipfile.ZipFile(root / name, "w", pack) as z:
                for entry, text in entries: z.writestr(entry, text)
        book("Web.epub", [("c/2.xhtml", "<p>second &amp; &notit; &NotEqualTilde; &#8364;&#x80; &#0;&#xD800;&#1;&#99999999999; &unknown; &copy &;</p>"),
             ("c/1.HTML", "<html><Script>var a = '<p>'</SCRIPT ></script><style>x</style> first &copy; chapter\n\n \xa0 two <scripted>on</scripted><style>never closed"),
             ("c/3.htm", "ab"), ("Ω.html", "greek name"), ("c/é.html", "<p>accent"), ("notes.txt", "no"), ("META-INF/container.xml", box),
             ("O/b.opf", opf("The  Real\nTitle &amp;amp; More", "An Author"))])
        book("Stored.epub", [("a.html", "stored text here"), ("x.OPF", opf("Untitled", "X"))], zipfile.ZIP_STORED)
        book("Packed oddly.epub", [("a.html", "bzip text here")], zipfile.ZIP_BZIP2)
        book("Bad package.epub", [("a.html", "text &nbsp;of it"), ("x.opf", "<package><title>&nbsp;</package>")])
        (root / "Not a zip.epub").write_bytes(b"PK\x03\x04 nothing of the kind")
        raw = (root / "Stored.epub").read_bytes()
        (root / "Damaged.epub").write_bytes(raw.replace(b"stored text", b"stOred text"))
        (root / "Glued.epub").write_bytes(b"something before it" + raw)
        (root / "Commented.epub").write_bytes(raw[:-2] + struct.pack("<H", 5) + b"hello")
        (root / "Cut.epub").write_bytes(raw[:-30])
        at = raw.find(b"PK\x01\x02")
        last = raw.rfind(b"PK\x01\x02")
        (root / "Long comment.epub").write_bytes(raw[:last + 32] + b"\x09\x00" + raw[last + 34:])
        (root / "Overlapping.epub").write_bytes(raw[:last + 42] + struct.pack("<L", 3) + raw[last + 46:])
        (root / "Of the future.epub").write_bytes(raw[:at + 6] + b"\x7f" + raw[at + 7:])
        (root / "Understated.epub").write_bytes(raw[:at + 24] + struct.pack("<L", 4) + raw[at + 28:])
        for name, info in {"g1_prnt": "Title:  Die  Traumdeutung\nAuthor: Sigmund: Freud\nPages: 3", "Junk": "Title: Microsoft Word - a.docx\nAuthor: user",
                           "Untold": "Title: ab\nAuthor: x", "Greek": "Title: Ἱστορία\nAuthor: ADMIN", "Twice": "Title: One thing\nTitle: Another thing"}.items():
            (root / f"{name}.pdf").write_text("text of it"); (root / f"{name}.pdf.info").write_text(info)
        (root / "Calibre").mkdir()
        (root / "Calibre/x1.pdf").write_text("text"); (root / "Calibre/metadata.opf").write_text(opf("Le Rouge et le Noir", "Stendhal"))
        """#

    func testRecognisedPagesOfABookThatIsReadAgainAreKeptOnlyWhenItsFilesAreTheSame() throws {
        try engines.put("Scan.pdf", "\u{c}\u{c}\u{c}\u{c}")
        try readWithPython()
        try engines.copyPythonHome()
        let name = TwoEngines.cacheName("Scan")
        let page = #"{"src": "pdf", "page": 3, "text": "recognised words, more than twenty", "images": []}"#
        let book = "\u{c}a page of its own words\u{c}few\u{c}\u{c}"
        for isSame in [true, false] {
            try engines.put("Scan.pdf", book)
            let size = isSame ? book.utf8.count : 5
            try engines.writeInBoth("text/\(name).jsonl", page + "\n")
            try engines.writeInBoth("text/\(name).ocr", #"{"state": "done"}"#)
            try engines.writeInBoth("text/\(name).sig", #"{"retry": ["x"], "attempts": 1, "of": [["Scan.pdf", \#(size)]]}"#)
            try readWithPython()
            try readWithSwift()
            for kind in ["jsonl", "sig", "ocr"] { try engines.assertSame("text/\(name).\(kind)") }
            let kept = try String(contentsOf: engines.data("swift").appending(path: "text/\(name).jsonl"), encoding: .utf8).contains("recognised")
            XCTAssertEqual(kept, isSame)
        }
    }

    func testABookWhoseReaderIsMissingIsTriedThreeTimesAndThenLeft() throws {
        try engines.useStandInTools(["pdftotext"])
        try FileManager.default.removeItem(at: engines.folder.appending(path: "bin/djvutxt"))
        try engines.put("Old.djvu", "one page here")
        let sig = engines.data("swift").appending(path: "text/\(TwoEngines.cacheName("Old")).sig")
        for attempt in 1...2 {
            try readWithSwift()
            XCTAssertTrue(try String(contentsOf: sig, encoding: .utf8).contains(#""attempts": \#(attempt), "of": [["Old.djvu", 13]]"#))
        }
        try readWithSwift()
        XCTAssertEqual(try String(contentsOf: sig, encoding: .utf8), #"[["Old.djvu", 13]]"#)
    }

    func testABookOutOfReachKeepsItsTextAndABookThatLeftLosesIt() throws {
        for name in ["Stays.pdf", "Leaves.pdf"] { try engines.put(name, "words of the book") }
        try readWithPython()
        try engines.copyPythonHome()
        let library = engines.library
        try FileManager.default.removeItem(at: library.appending(path: "Stays.pdf"))
        try FileManager.default.removeItem(at: library.appending(path: "Leaves.pdf"))
        let books = #"[{"id": 0, "key": "Stays", "title": "Stays", "author": "", "files": ["Stays.pdf"], "md": []}]"#
        try engines.writeInBoth("inventory.json", books)
        try engines.python(["-c", "import extract; extract.main()"])
        XCTAssertEqual(try TextReading.run(home: engines.swiftHome()), 0)
        try assertSameText()
        XCTAssertEqual(try names("swift").count, 3)
    }

    /// What a book's reader prints without end is cut, and one that never answers is stopped with what it started.
    func testAReaderThatNeverEndsIsStopped() throws {
        let clock = ContinuousClock(), start = clock.now
        let program = HelperProgram(environment: ["PATH": "/usr/bin:/bin"])
        XCTAssertThrowsError(try program.output(["sh", "-c", "sleep 30 & sleep 30"], timeout: 0.3)) { XCTAssertTrue($0 is HelperProgram.TooSlow) }
        XCTAssertEqual(try program.output(["yes"], timeout: 20, limit: 1000).count, 1000)
        XCTAssertThrowsError(try program.output(["false"], timeout: 5, check: true))
        XCTAssertThrowsError(try program.output(["no-such-program"], timeout: 5))
        XCTAssertLessThan(clock.now - start, .seconds(10))
    }

    /// A note saved while its book is read: the text is the older one, and must not pass for the newer.
    func testABookThatChangesWhileItIsReadIsReadAgain() throws {
        try engines.useStandInTools()
        try engines.put("Notes.pdf", "the first words")
        try engines.put("Notes.pdf.info", "Pages: 1")
        try engines.putTool("pdftotext", "cat \"$4\"; [ -f \"$4.done\" ] || { printf ' and later ones' >> \"$4\"; touch \"$4.done\"; }")
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        let index = try XCTUnwrap(IndexFile.current(home: engines.swiftHome()))
        XCTAssertEqual(try Database(index).run("SELECT unz(z) FROM pages")[0][0].string, "the first words and later ones")
    }

    /// An update that ends between a new book's text and the note of what it was read from. Without a note the text
    /// would be trusted, as one from before there were notes.
    func testATextLeftWithoutItsNoteIsNotTrusted() throws {
        try engines.put("Notes/Notes.md", "the first words")
        let home = try engines.swiftHome()
        _ = try LibraryScan.refresh(home: home, full: false)
        let cache = try TextCache(key: XCTUnwrap(TextReading.Book.all(home: home).first).key, home: home)
        let blocked = home.textFolder / "\(cache.name).sig.tmp"
        try blocked.makeFolder()
        XCTAssertThrowsError(try TextReading.run(home: home))
        try FileManager.default.removeItem(atPath: blocked.text)
        try engines.put("Notes/Notes.md", "the first words and later ones")
        _ = try TextReading.run(home: home)
        XCTAssertTrue(try String(decoding: cache.text.contents(), as: UTF8.self).contains("later"))
    }
}
