import SQLite3
import XCTest

final class UpdateLoopTests: XCTestCase {
    private struct Failure: Error {}
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        try engines.useStandInReader()
    }
    override func tearDown() { engines.remove() }

    /// The order of the work of a run whose scans are three books.
    private func steps(index: @escaping () throws -> Void = {}) throws -> [String] {
        var done: [String] = []
        _ = try UpdateLoop.recogniseScans(shouldStop: { false }, scans: { _, onBook in for _ in 0..<3 { try onBook() } },
                                          garbled: { _, _ in done.append("garbled") }, index: { done.append("index"); try index() })
        return done
    }

    func testRecognisedBooksAreIndexedAtOnceAndAtTheEndAndBeforeGarbleIsLookedFor() throws {
        XCTAssertEqual(try steps(), ["index", "index", "garbled"])
    }

    func testAnIndexPassThatFailsIsNotRunAgain() {
        var passes = 0
        XCTAssertThrowsError(try steps { passes += 1; throw Failure() })
        XCTAssertEqual(passes, 1)
    }

    /// Catches a full disk told as "the update failed", with a number and no cause.
    func testAFullDiskIsToldFromOtherFailures() {
        let isFull: [any Error] = [FileError(PosixPath("/a"), code: ENOSPC), DatabaseError(code: SQLITE_FULL, message: ""), CocoaError(.fileWriteOutOfSpace)]
        for error in isFull { XCTAssertEqual(UpdateLoop.status(after: error), 74, "\(error)") }
        XCTAssertEqual(UpdateLoop.status(after: LibraryUnreachable(errorDescription: nil)), 75)
        XCTAssertEqual(UpdateLoop.status(after: FileError(PosixPath("/a"), code: EACCES)), EXIT_FAILURE)
    }

    /// Catches a disk that fills up while a scan is read: the run that says all went well, and the book that is held to have
    /// failed, waits for hours and after three such times is never read.
    func testADiskThatFillsUpIsToldAndCostsNoBookItsTurn() throws {
        let words = String(repeating: "recognised words of a page ", count: 20_000)
        try engines.put("Scan.pdf", "\u{C}\u{C}\u{C}\u{C}")
        try engines.put("Scan.pdf.said", "{\"page\": 1, \"text\": \"\(words)\"}\n")
        // What is left has room for the note of a failure, and not for the text.
        try engines.putTool("reader", """
            dd if=/dev/zero of="$HOME/spare" bs=100k count=2 2>/dev/null
            dd if=/dev/zero of="$HOME/filler" bs=4k 2>/dev/null
            rm "$HOME/spare"
            cat "$1.said"
            """)
        engines.extra["ZETESIS_OCR"] = engines.folder.appending(path: "bin/reader").path
        let home = engines.home("swift"), image = engines.folder.appending(path: "small.dmg")
        try hdiutil(["create", "-quiet", "-size", "12m", "-fs", "HFS+", "-volname", "small", image.path])
        try hdiutil(["attach", "-quiet", "-nobrowse", "-mountpoint", home.path, image.path])
        defer { try? hdiutil(["detach", "-quiet", "-force", home.path]) }
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).0, DiskFull.status)
        // There is room again.
        try FileManager.default.removeItem(at: home.appending(path: "filler"))
        try engines.putTool("reader", "cat \"$1.said\"")
        let (status, said) = try engines.runProgram(["update", "--now"])
        XCTAssertEqual(status, EXIT_SUCCESS)
        XCTAssertTrue(said.contains("@ocr 0 1"), said)
    }

    private func hdiutil(_ arguments: [String]) throws {
        let process = try Process.run(URL(filePath: "/usr/bin/hdiutil"), arguments: arguments)
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "hdiutil \(arguments[0])")
    }

    /// A library that is not there has no newest change, which could read as "nothing changed: go on".
    func testLongWorkStopsWhenTheLibraryGoesAway() throws {
        try engines.put("One.pdf", "x")
        let changes = LibraryChanges(home: try engines.swiftHome()), now = Date().timeIntervalSince1970 + 1
        XCTAssertFalse(changes.movedOn(since: now))
        try FileManager.default.moveItem(at: engines.library, to: engines.folder.appending(path: "away"))
        XCTAssertTrue(changes.movedOn(since: now))
    }

    func testTheNewestChangeIsTheOneThatPythonSees() throws {
        for path in ["Old/a.pdf", "New/b.pdf", "Later/c.pdf", ".hidden/d.pdf", "_SEARCH/e.pdf", "x_jp2/f.jpg"] { try engines.put(path, "x") }
        // Files are looked at only in folders that changed lately; a time still to come says nothing.
        let day = 86400.0, now = Date().timeIntervalSince1970
        for (path, time) in [("Later/c.pdf", now + 1000 * day), ("Later", now + 1000 * day), ("Old", now - 9 * day)] {
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: time)], ofItemAtPath: engines.library.appending(path: path).path)
        }
        let look = "import update; print(repr(update.last_change()), end='')"
        for path in ["New/b.pdf", ".hidden/d.pdf", "New/more.pdf"] {
            usleep(20_000)
            try engines.put(path, "more")
            XCTAssertEqual("\(LibraryChanges(home: try engines.swiftHome()).last())", try engines.python(["-c", look]), path)
        }
    }

    /// A whole update by each program, of a library with something in it for every step.
    func testAnUpdateLeavesWhatPythonLeaves() throws {
        try engines.useStandInServer()
        engines.extra["ZETESIS_SEMANTIC"] = "1"
        // The folder is there already: to make it changes the library, and Python would go once more.
        engines.extra["ZETESIS_TOPIC_FOLDERS"] = "1"
        try FileManager.default.createDirectory(at: engines.library.appending(path: "_Topics"), withIntermediateDirectories: true)
        let words = "Words of a page that is long enough to be described by what it says "
        try engines.put("Art/Book.pdf", words + "\u{C}" + words + "\u{C}")
        try engines.put("Scan.pdf", words + "\u{C}\u{C}\u{C}\u{C}")
        try engines.put("Scan.pdf.said", "{\"page\": 2, \"text\": \"\(words) recognised\"}\n")
        try engines.put("Notes/Notes.md", "# Notes\n\(words)\n")
        let theirs = try engines.python(["update.py", "--now"])
        let (status, ours) = try engines.runProgram(["update", "--now"])
        XCTAssertEqual(status, 0)
        try engines.assertSame("inventory.json")
        try engines.assertSameText()
        let dump = """
            import build_index as b, config
            con = b.connect(config.current_db())
            print(*con.execute("SELECT id, key, title, pages, files FROM books"), *con.execute("SELECT id, src, page, images, unz(z) FROM pages"), sep="\\n")
            for t in ("embedded", "vectors"): print(*con.execute(f"SELECT rowid, * FROM {t}" if t == "vectors" else "SELECT book, model FROM embedded"), sep="\\n")
            """
        XCTAssertEqual(try engines.python(["-c", "import os; os.environ['HOME'] = '\(engines.home("swift").path)'\n" + dump]), try engines.python(["-c", dump]))
        try engines.assertSame("topics.json")
        // The stamp is of when each engine read the texts.
        func unstamped(_ file: String, _ engine: String) throws -> String { try engines.made(file, by: engine).replacing(#/"stamp": "[0-9a-f]+"/#, with: "stamp") }
        for file in ["papers.json", "report.json"] { XCTAssertEqual(try unstamped(file, "swift"), try unstamped(file, "python"), file) }
        // What the app follows the update by. A mark that the index is new may come more often, as the clock has it.
        // Python did not look the index through.
        func followed(_ said: String) -> [String] {
            said.components(separatedBy: "\n").filter { $0.hasPrefix("@") && !["@indexed", "@phase checking"].contains($0) }
        }
        XCTAssertEqual(followed(ours), followed(theirs))
        XCTAssertTrue(ours.contains("@phase books") && ours.contains("@phase topics") && ours.contains("@indexed"), ours)
        XCTAssertTrue(ours.contains("@meaning 3 3"))
    }

    func testStoppingAnUpdateStopsTheReaderOfPicturesAndTheScanWaits() throws {
        try engines.put("Scan.pdf", "a title page with enough words\u{C}\u{C}\u{C}\u{C}")
        let pid = engines.folder.appending(path: "pid")
        try engines.putTool("reader", "echo '{\"page\": 2, \"text\": \"words\"}'; ps -o nice= -p $$ > '\(pid.path).nice'; echo $$ > '\(pid.path)'; exec sleep 60")
        let process = try engines.startProgram(["update", "--now"], output: .nullDevice)
        func reader() -> pid_t? { (try? String(contentsOf: pid, encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .newlines)) } }
        for _ in 0..<200 where reader() == nil { usleep(50_000) }
        process.terminate()
        process.waitUntilExit()
        let left = try XCTUnwrap(reader())
        defer { kill(left, SIGKILL) }
        for _ in 0..<40 where kill(left, 0) == 0 { usleep(50_000) }
        XCTAssertNotEqual(kill(left, 0), 0, "the reader runs on")
        XCTAssertEqual(process.terminationStatus, 128 + SIGTERM)
        XCTAssertEqual(try String(contentsOfFile: pid.path + ".nice", encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), "10",
                       "hours of work give way to what the person does")
        let note = try String(contentsOf: engines.data("swift").appending(path: "text/\(TwoEngines.cacheName("Scan")).ocr"), encoding: .utf8)
        XCTAssertTrue(note.contains("pending"), note)
        XCTAssertTrue(try String(contentsOf: engines.home("swift").appending(path: "Library/Logs/Zetesis.log"), encoding: .utf8).contains("stopped:"))
    }

    func testALibraryThatLostItsBooksIsLeftAloneWithTheStatusThatTheAppKnows() throws {
        try engines.put("One.pdf", "x")
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        let before = try Data(contentsOf: engines.data("swift").appending(path: "inventory.json"))
        try FileManager.default.removeItem(at: engines.library.appending(path: "One.pdf"))
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 75)
        XCTAssertEqual(try Data(contentsOf: engines.data("swift").appending(path: "inventory.json")), before)
    }
}
