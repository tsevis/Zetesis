import XCTest

/// The engine as a program: how it begins beside another one, and how it ends.
final class ProgramTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
    }
    override func tearDown() { engines.remove() }

    private func start(_ job: String) throws -> (process: Process, out: Pipe) {
        let process = Process(), out = Pipe()
        process.executableURL = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appending(path: "zetesis-engine")
        process.arguments = job.split(separator: " ").map(String.init)
        process.environment = engines.environment("swift")
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        return (process, out)
    }

    private func waitUntil(_ isDone: () -> Bool) -> Bool {
        for _ in 0..<200 where !isDone() { usleep(50_000) }
        return isDone()
    }

    /// Two updates at once would write each other's temporary files, and delete each other's index.
    func testAJobLeavesTheLibraryToTheUpdateThatRuns() throws {
        try engines.put("a.pdf", "words")
        try FileManager.default.createDirectory(at: engines.support("swift"), withIntermediateDirectories: true)
        let lock = open(engines.support("swift").appending(path: "\(engines.id).lock").path, O_WRONLY | O_CREAT, 0o600)
        XCTAssertEqual(flock(lock, LOCK_EX), 0)
        for isHeld in [true, false] {
            let (process, out) = try start("inventory")
            let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            XCTAssertEqual(said, isHeld ? "@busy\n" : "changed\n")
            XCTAssertEqual(FileManager.default.fileExists(atPath: engines.data("swift").appending(path: "inventory.json").path), !isHeld)
            if isHeld { close(lock) }
        }
    }

    /// The app quits in the middle of a book: its reader must not run on alone, nor half of the book be kept.
    func testStoppingTheEngineStopsTheReaderAndKeepsNothingOfTheBook() throws {
        try engines.put("a.pdf", "words")
        _ = try LibraryScan.refresh(home: engines.swiftHome(), full: false)
        let note = engines.folder.appending(path: "reader.pid"), tool = engines.folder.appending(path: "bin/pdftotext")
        try Data("#!/bin/sh\necho the first words of the book\necho $$ > '\(note.path)'\nexec sleep 60\n".utf8).write(to: tool)
        let (process, _) = try start("text")
        func reader() -> pid_t? { (try? String(contentsOf: note, encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .newlines)) } }
        XCTAssertTrue(waitUntil { reader() != nil })
        process.terminate()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 128 + SIGTERM)
        let pid = try XCTUnwrap(reader())
        defer { kill(pid, SIGKILL) }
        XCTAssertTrue(waitUntil { kill(pid, 0) != 0 }, "the reader runs on")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: engines.data("swift").appending(path: "text").path), [])
    }

    /// An app that crashed stops nothing. The update it began would go on alone for hours, and hold up the next one.
    func testAnUpdateEndsWithTheAppThatFollowedIt() throws {
        for n in 0..<3 { try engines.put("\(n).pdf", "words") }
        let (process, out) = try start("update --now")
        XCTAssertFalse(out.fileHandleForReading.availableData.isEmpty)
        try out.fileHandleForReading.close()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 128 + SIGTERM)
    }

    /// A few kilobytes of names for text can unfold to gigabytes: a package that gives any is refused, also one that does not use it.
    func testAPackageThatNamesTextOfItsOwnIsRefused() throws {
        try engines.put("Book/a.pdf", "words")
        let home = try engines.swiftHome(), book = home.folders.place("Book/a.pdf")
        func title(_ names: String, _ title: String) throws -> String? {
            try engines.put("Book/metadata.opf", "\(names)<package xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>\(title)</dc:title></package>")
            return EmbeddedTitle.read([book], home: home)?.title
        }
        XCTAssertEqual(try title("", "On mosaics"), "On mosaics")
        XCTAssertNil(try title("<!DOCTYPE p [<!ENTITY b \"x\">]>", "On mosaics"))
    }

    func testAnEmptyPieceOfPageTextIsAnErrorAndNotACrash() throws {
        let db = try Database(PosixPath(engines.folder.appending(path: "x.db").path), creating: true)
        XCTAssertThrowsError(try db.run("SELECT unz(x'')"))
    }
}
