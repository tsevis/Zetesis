import XCTest

/// What stands in a library may be damaged, no book at all, or closed to the engine, and a list of its own may be cut
/// short: nothing of that may keep the other books from being read.
final class OddFilesTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        try engines.put("Good.txt", "a sound book about mosaics")
    }
    override func tearDown() { engines.remove() }

    private func update(line: UInt = #line) throws { XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0, line: line) }

    private func text(of key: String) throws -> String {
        try String(contentsOf: engines.data("swift").appending(path: "text/\(TwoEngines.cacheName(key)).jsonl"), encoding: .utf8)
    }

    /// What the work takes of the processor, in nanoseconds: by the clock it would also count the time other programs had it.
    /// The least of three, for the first also pays for what is made once, and any may fall on a slower core.
    private func cost(_ work: () -> Void) -> Double {
        (0..<3).map { _ in
            let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            work()
            return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
        }.min() ?? 0
    }

    /// The last entry of the package says it is 2^63 - 1 bytes long.
    private static let hugeEPUB = #"""
        import io, os, struct, zipfile
        b = io.BytesIO()
        with zipfile.ZipFile(b, "w") as z:
            z.writestr("META-INF/container.xml", '<container><rootfiles><rootfile full-path="c.opf"/></rootfiles></container>')
            z.writestr("c.opf", '<package><manifest><item id="a" href="a.xhtml" media-type="application/xhtml+xml"/></manifest>'
                                '<spine><itemref idref="a"/></spine></package>')
            z.writestr("a.xhtml", "<p>words of the chapter</p>")
        data = b.getvalue(); end = data.rfind(b"PK\5\6"); last = data.rfind(b"PK\1\2", 0, end)
        offset, name = struct.unpack("<I", data[end + 16:end + 20])[0], struct.unpack("<H", data[last + 28:last + 30])[0]
        head = bytearray(data[last:last + 46 + name]); struct.pack_into("<I", head, 20, 0xFFFFFFFF); struct.pack_into("<H", head, 30, 12)
        new = data[:last] + bytes(head) + struct.pack("<HHQ", 1, 8, 2**63 - 1)
        tail = bytearray(data[end:]); struct.pack_into("<I", tail, 12, len(new) - offset)
        open(os.path.join(os.environ["ZETESIS_LIBRARY"], "Huge.epub"), "wb").write(new + bytes(tail))
        """#

    func testABookOfAnImpossibleSizeKeepsNoOtherFromBeingRead() throws {
        try engines.python(["-c", Self.hugeEPUB])
        try update()
        XCTAssertTrue(try text(of: "Good").contains("mosaics"))
    }

    /// A few kilobytes can unpack to gigabytes, and the size that the package gives need not be true.
    func testAPackedFileIsUnpackedNoFurtherThanAsked() throws {
        try engines.python(["-c", """
            import os, zipfile
            with zipfile.ZipFile(os.path.join(os.environ["ZETESIS_LIBRARY"], "Bomb.epub"), "w", zipfile.ZIP_DEFLATED) as z: z.writestr("a.xhtml", "x" * 3_000_000)
            """])
        let zip = try ZipArchive(PosixPath(engines.library.appending(path: "Bomb.epub").path)), entry = try XCTUnwrap(zip.entry(named: "a.xhtml"))
        XCTAssertEqual(try zip.read(entry, limit: 1000).count, 1000)
    }

    /// The engine's folder may be on a disk that others write to: what it adds to its log must not go where a link leads.
    func testNothingIsAddedToAFileThroughALink() throws {
        let theirs = engines.folder.appending(path: "theirs.txt"), log = engines.folder.appending(path: "engine.log")
        try Data("dear".utf8).write(to: theirs)
        try FileManager.default.createSymbolicLink(at: log, withDestinationURL: theirs)
        XCTAssertThrowsError(try SafeWrite.append("a line\n", to: PosixPath(log.path)))
        XCTAssertEqual(try Data(contentsOf: theirs), Data("dear".utf8))
    }

    func testAPipeWithABooksNameIsNoBook() throws {
        let names = ["Pipe.epub", "Pipe.txt"].map { engines.library.appending(path: $0) }
        for name in names { XCTAssertEqual(mkfifo(name.path, 0o600), 0) }
        _ = try LibraryScan.refresh(home: engines.swiftHome(), full: false)
        XCTAssertFalse(try String(contentsOf: engines.data("swift").appending(path: "inventory.json"), encoding: .utf8).contains("Pipe"))
        // Whoever waits for a pipe to be written to waits for ever: this lets go of it.
        let release = Thread { for _ in 0..<10 { usleep(300_000); for name in names { close(open(name.path, O_WRONLY | O_NONBLOCK)) } } }
        release.start()
        XCTAssertThrowsError(try PosixPath(names[1].path).contents())
        XCTAssertThrowsError(try ZipArchive(PosixPath(names[0].path)))
    }

    func testABookThatMayNotBeReadYetIsReadOnceItMay() throws {
        try engines.put("Closed.txt", "words behind a closed door")
        let file = engines.library.appending(path: "Closed.txt").path, fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: file)
        for _ in 0..<4 { try update() }
        try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file)
        try update()
        XCTAssertTrue(try text(of: "Closed").contains("closed door"))
    }

    func testListsCutShortAreMadeAnew() throws {
        try update()
        for name in ["inventory.json", "folders.json"] { try Data(#"[{"key": "Go"#.utf8).write(to: engines.data("swift").appending(path: name)) }
        try update()
        let list = try JSONReader.read(engines.swiftHome().inventory.contents()).array
        XCTAssertEqual(list?.map { $0.object?["key"]?.string }, ["Good"])
    }

    /// With its list cut short too, an empty library is still more likely a disk that is not connected.
    func testAnEmptyLibraryIsNotBelievedWhenItsListIsCutShort() throws {
        try update()
        try Data("[{".utf8).write(to: engines.data("swift").appending(path: "inventory.json"))
        try FileManager.default.removeItem(at: engines.library.appending(path: "Good.txt"))
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, LibraryUnreachable.status)
        XCTAssertTrue(try text(of: "Good").contains("mosaics"))
    }

    /// The app finds the index only through the pointer.
    func testAPointerCutShortIsWrittenAgain() throws {
        try update()
        let pointer = try engines.swiftHome().pointer, whole = try pointer.contents()
        try whole.prefix(whole.count / 2).write(to: URL(filePath: pointer.text))
        try update()
        XCTAssertEqual(try pointer.contents(), whole)
    }

    /// A Greek book that is one long chapter once took minutes: its accents were taken off in a time that grew with
    /// the square of its length. Four times the text may take about four times as long, never sixteen.
    func testAccentsComeOffLongTextInATimeThatGrowsWithIt() {
        let line = "Η ιστορία της τέχνης, από τον Όμηρο ώς τον Θεοτοκόπουλο· 각 e\u{301}\u{323} Å ﬁ ΐ\n"
        func time(_ count: Int, _ fold: (String) -> Int) -> Double {
            let text = String(repeating: line, count: count)
            return cost { XCTAssertGreaterThan(fold(text), 0) }
        }
        for fold in [{ $0.folded.utf8.count }, { Letters($0.unicodeScalars).folded.count }] as [(String) -> Int] {
            XCTAssertLessThan(time(16_000, fold) / time(4_000, fold), 9)
        }
        let whole = String(repeating: line, count: 200)
        let expected = String(String.UnicodeScalarView(whole.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            $0.properties.canonicalCombiningClass == .notReordered
        }))
        XCTAssertEqual(Array(whole.folded.utf8), Array(expected.utf8))
        XCTAssertEqual(Letters(whole.unicodeScalars).folded, Letters(expected.unicodeScalars))
    }

    func testAHyphenBeforeManyEmptyLinesIsLookedAtOnce() {
        func time(_ count: Int) -> Double {
            let text = Letters(("a-" + String(repeating: "\n", count: count) + "!").unicodeScalars)
            return cost { _ = TitleWords.oneLine(text) }
        }
        XCTAssertLessThan(time(20_000) / time(5_000), 9)
        XCTAssertEqual(TitleWords.oneLine(Letters("mosa-\n \nics and glass-\nware".unicodeScalars)).string, "mosaics and glassware")
    }

    /// Neither the list nor an index says how many books there were, but the texts that were read do.
    func testTextsAreNotThrownAwayWhenNothingSaysWhoseTheyAre() throws {
        try update()
        try Data("[{".utf8).write(to: engines.data("swift").appending(path: "inventory.json"))
        let home = try engines.swiftHome(), index = try XCTUnwrap(IndexFile.current(home: home))
        for file in [index.text, index.text + "-wal", index.text + "-shm", home.pointer.text] { unlink(file) }
        try FileManager.default.removeItem(at: engines.library.appending(path: "Good.txt"))
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, LibraryUnreachable.status)
        XCTAssertTrue(try text(of: "Good").contains("mosaics"))
    }

    func testTitlesCutShortAreMadeAnew() throws {
        try engines.put("Laws (Plato).txt", "a book whose name says whose it is")
        try FileManager.default.removeItem(at: engines.library.appending(path: "Good.txt"))
        try update()
        try Data("{".utf8).write(to: URL(filePath: engines.swiftHome().metadata.text))
        try update()
    }

    /// What a closed file would say of the book is asked again, and what the open one says is kept meanwhile.
    func testABookKeepsTheTitleOfItsOpenFileWhileAnotherIsClosed() throws {
        try engines.python(["-c", #"""
            import os, zipfile
            with zipfile.ZipFile(os.path.join(os.environ["ZETESIS_LIBRARY"], "x17.epub"), "w") as z:
                z.writestr("META-INF/container.xml", '<container><rootfiles><rootfile full-path="c.opf"/></rootfiles></container>')
                z.writestr("c.opf", '<package xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata><dc:title>On Glass</dc:title>'
                                    '<dc:creator>Ann Writer</dc:creator></metadata><manifest><item id="a" href="a.xhtml" '
                                    'media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/></spine></package>')
                z.writestr("a.xhtml", "<p>words of the chapter</p>")
            """#])
        try engines.put("x17.pdf", "closed")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: engines.library.appending(path: "x17.pdf").path)
        try update()
        let titles = try JSONReader.read(engines.swiftHome().metadata.contents()).object
        XCTAssertEqual(titles?["x17"]?.object?["title"]?.string, "On Glass")
        XCTAssertEqual(titles?["x17"]?.object?["files"]?.strings, ["x17.epub"])
    }

    /// Garbled text may be one letter with thousands of accents. Unicode itself asks nobody to follow more than thirty.
    func testALetterWithEndlessAccentsIsComposedInATimeThatGrowsWithThem() {
        func time(_ count: Int) -> Double {
            let text = Letters(("e" + String(repeating: "\u{323}\u{301}", count: count)).unicodeScalars)
            return cost { _ = text.composed }
        }
        XCTAssertLessThan(time(40_000) / time(10_000), 9)
        XCTAssertEqual(Letters("ο\u{301}ρος e\u{301}\u{323}".unicodeScalars).composed, "όρος \u{1EB9}\u{301}".precomposedStringWithCanonicalMapping.letters)
    }
}
