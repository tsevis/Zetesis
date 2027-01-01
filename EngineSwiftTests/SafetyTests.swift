import XCTest

final class SafetyTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        try engines.put("One.pdf", "a page about mosaics in Delos")
        try engines.put("One.pdf.info", "Pages: 1")
        try FileManager.default.createDirectory(at: engines.data("swift"), withIntermediateDirectories: true)
    }
    override func tearDown() { engines.remove() }

    private var topics: URL { engines.data("swift").appending(path: "topics.json") }
    private func setTopic(_ topic: String) throws {
        try SetTopic.run(Data(#"[{"key": "One", "topic": "\#(topic)", "auto": false}]"#.utf8), home: engines.swiftHome())
    }

    /// What was put aside of topics that could not be read.
    private func damagedTopics() throws -> [Data] {
        try FileManager.default.contentsOfDirectory(at: topics.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("topics.json.damaged") }.map { try Data(contentsOf: $0) }
    }

    func testGoingBackBringsTopicsAndChoicesAndCanBeUndone() throws {
        let copies = SafetyCopies(home: try engines.swiftHome()), noon = Date(timeIntervalSince1970: 1_800_000_000)
        try setTopic("Mosaics")
        try copies.keep(choices: Data("first".utf8), now: noon)
        try copies.keep(choices: Data("first".utf8), now: noon + 5)
        XCTAssertEqual(try copies.list().map(\.topics), [1], "the same again is no other copy")
        try setTopic("Mistake")
        let back = try copies.goBack(.init(name: copies.list()[0].name, choices: Data("second".utf8)))
        XCTAssertEqual(String(decoding: back, as: UTF8.self), "first")
        XCTAssertTrue(try String(contentsOf: topics, encoding: .utf8).contains("Mosaics"))
        let mistake = try XCTUnwrap(copies.list().first { $0.made != noon.timeIntervalSince1970 })
        XCTAssertEqual(try copies.goBack(.init(name: mistake.name, choices: back)), Data("second".utf8))
        XCTAssertTrue(try String(contentsOf: topics, encoding: .utf8).contains("Mistake"))
        XCTAssertThrowsError(try copies.goBack(.init(name: "../Choices", choices: Data())))
    }

    func testOldCopiesThinOutAndTheLastOfEveryMonthStays() {
        let now = ISO8601DateFormatter().date(from: "2026-12-30T12:00:00Z")!
        let gone = SafetyCopies.superfluous(["20261230-090000", "20261230-100000", "20261227-090000", "20261227-200000",
                                             "20261215-090000", "20261215-200000", "20261010-090000", "20261020-090000", "20260905-090000"], now: now)
        XCTAssertEqual(gone, ["20261010-090000", "20261215-090000"])
    }

    func testDamagedTopicsComeBackAtTheNextUpdate() throws {
        try setTopic("Mosaics")
        try SafetyCopies(home: try engines.swiftHome()).keep(choices: Data())
        let broken = Data(#"{"One": {"top"#.utf8)
        try broken.write(to: topics)
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        XCTAssertTrue(try String(contentsOf: topics, encoding: .utf8).contains("Mosaics"))
        XCTAssertEqual(try damagedTopics(), [broken], "the damaged ones may still be mended by hand")
    }

    func testGoingBackLosesNothingOfWhatIsThereNow() throws {
        let copies = SafetyCopies(home: try engines.swiftHome()), noon = Date() - 3600
        try setTopic("Mosaics")
        try copies.keep(choices: Data("first".utf8), now: noon)
        try copies.keep(choices: Data("second".utf8), now: noon)
        XCTAssertEqual(try copies.list().count, 2, "two in one second")
        let broken = Data(#"{"One": {"top"#.utf8)
        try broken.write(to: topics)
        _ = try copies.goBack(.init(name: copies.list()[0].name, choices: Data("third".utf8)))
        XCTAssertTrue(try String(contentsOf: topics, encoding: .utf8).contains("Mosaics"))
        XCTAssertEqual(try damagedTopics(), [broken])
        let newest = try XCTUnwrap(copies.list().last)
        XCTAssertEqual(try copies.goBack(.init(name: newest.name, choices: Data("first".utf8))), Data("third".utf8))
    }

    func testAStrainedMacWithNothingLeftToDoDoesNotKeepTheUpdate() throws {
        final class Looks: @unchecked Sendable { var count = 0 }
        let looks = Looks()
        var strain = Strain { looks.count += 1; return looks.count < 50 }
        strain.pause = 0.001
        _ = try UpdateLoop(home: engines.swiftHome(), strain: strain).run(now: true, full: false)
        XCTAssertEqual(looks.count, 0)
    }

    func testADamagedIndexIsNeverKeptInPlaceOfASoundOne() throws {
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        let care = IndexCare(home: try engines.swiftHome()), kept = try engines.swiftHome().safetyFolder / "index.db"
        XCTAssertEqual(try care.examine(), .sound)
        let sound = try kept.contents()
        try damage(index())
        try care.keepBeforeChange(index())
        XCTAssertEqual(try kept.contents(), sound)
    }

    /// The index in use, and what it says is in it.
    private func index() throws -> PosixPath { try XCTUnwrap(IndexFile.current(home: engines.swiftHome())) }
    private func damage(_ path: PosixPath) throws {
        let file = try FileHandle(forUpdating: URL(filePath: path.text)), end = try file.seekToEnd()
        // Its first page stays: it opens, and only what is inside is lost.
        try file.seek(toOffset: 4096)
        try file.write(contentsOf: Data(repeating: 0xA5, count: Int(end) - 4096))
        try file.close()
        for ending in ["-wal", "-shm"] { unlink(path.text + ending) }
    }

    func testADamagedIndexIsReplacedByTheCopyWithItsVectors() throws {
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        try Database(index()).script("INSERT INTO vectors VALUES(1, x'00')")
        XCTAssertEqual(try IndexCare(home: engines.swiftHome()).examine(), .sound)
        try damage(index())
        XCTAssertEqual(try engines.runProgram(["update", "--now", "--check"]).status, 0)
        let db = try Database(index())
        XCTAssertEqual(try db.run("SELECT count(*) FROM vectors")[0][0].integer, 1)
        XCTAssertEqual(try db.run("SELECT key FROM books")[0][0].string, "One")
    }

    func testADamagedIndexWithoutACopyIsMadeAnew() throws {
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        try FileManager.default.removeItem(atPath: engines.swiftHome().safetyFolder.text)
        try damage(index())
        XCTAssertEqual(try engines.runProgram(["update", "--now", "--check"]).status, 0)
        XCTAssertEqual(try Database(index()).run("SELECT key FROM books")[0][0].string, "One")
    }

    func testTheIndexOfAnOlderFormIsKeptUntilTheNewOneIsSound() throws {
        XCTAssertEqual(try engines.runProgram(["update", "--now"]).status, 0)
        try Database(index()).script("PRAGMA user_version = 1")
        XCTAssertEqual(try engines.runProgram(["index"]).status, 0)
        XCTAssertEqual(try IndexFile.version(of: engines.swiftHome().safetyFolder / "index.db"), 1)
        XCTAssertEqual(try IndexFile.version(of: index()), IndexSchema.version)
    }

    func testLongWorkWaitsForAStrainedMacAndNoLongerThanItMust() throws {
        final class Looks: @unchecked Sendable { var left = 3 }
        let looks = Looks(), journal = Journal(home: try engines.swiftHome())
        var strain = Strain { looks.left -= 1; return looks.left > 0 }
        strain.pause = 0.001
        strain.wait(journal, thenPhase: "ocr") { false }
        XCTAssertEqual(looks.left, 0)
        var always = Strain { true }
        always.pause = 0.001
        always.wait(journal, thenPhase: "ocr") { true }
    }
}
