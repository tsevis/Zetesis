import XCTest

final class SetTopicTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws { engines = try TwoEngines() }
    override func tearDown() { engines.remove() }

    /// Two keys that differ only in how an accent is written are two books; a dictionary of Swift strings makes them one.
    private static let topics = #"""
        {"b\u0301ook": {"topic": "Old", "tags": ["x", "y"], "auto": true, "rule": 1, "numbered": true},
         "Ιστορία/Τέχνη": {"topic": "Ιστορία", "tags": []},
         "Ιστορι\#u{301}α/Τέχνη": {"topic": "Decomposed", "tags": ["ά"], "auto": true, "was": "Maths"},
         "z": {"topic": "Old", "auto": true, "rule": 0},
         "a/\"quoted\" \\ \u0001\u001f\u007f\t\u2028": {"topic": "\ud83d\ude00", "tags": null},
         "numbers": {"n": [0, -0, 12345678901234567890123, 0.1, 1.0, -0.0, 1e16, 1E15, 123456789.125, 0.0001, 0.00001,
                           1.5e-7, 1e999, NaN, 5e-324, 1.7976931348623157e308], "deep": {"empty": {}, "list": [[], [1]]}},
         "z": {"topic": "Twice", "tags": ["kept"], "auto": true}}
        """#

    func testMovesLeaveTheSameTopicsAsPython() throws {
        try engines.writeInBoth("topics.json", Self.topics)
        let moves = #"""
            [{"key": "z", "topic": " \u00a0\u001cNew\u3000\n", "auto": true, "isRename": true},
             {"key": "Ιστορι\#u{301}α\/Τέχνη", "topic": "Τέχνη", "auto": true, "isRename": false},
             {"key": "b\u0301ook", "topic": "Mine", "auto": false},
             {"key": "new", "topic": "", "auto": true, "isRename": true},
             {"key": "last", "topic": "One", "auto": false}, {"key": "new", "topic": "Two", "auto": true}]
            """#
        try engines.python(["set_topic.py"], input: moves)
        try SetTopic.run(Data(moves.utf8), home: engines.swiftHome())
        try engines.assertSame("topics.json")
    }

    func testTheFirstTopicOfALibraryIsWritten() throws {
        try engines.writeInBoth("kept", "")
        let moves = #"[{"key": "a", "topic": "First", "auto": false}]"#
        try engines.python(["set_topic.py"], input: moves)
        try SetTopic.run(Data(moves.utf8), home: engines.swiftHome())
        try engines.assertSame("topics.json")
    }

    func testTopicsThatCannotBeReadAreLeftAsTheyAre() throws {
        let broken = #"{"a": {"topic": "Cut sho"#
        try engines.writeInBoth("topics.json", broken)
        let moves = Data(#"[{"key": "a", "topic": "New", "auto": false}]"#.utf8)
        XCTAssertThrowsError(try SetTopic.run(moves, home: engines.swiftHome()))
        XCTAssertEqual(try String(contentsOf: engines.data("swift").appending(path: "topics.json"), encoding: .utf8), broken)
    }

    /// A disk that refuses for a moment is not a library without topics: taken for one, every topic would be lost.
    func testTopicsThatCannotBeReachedAreNotReplaced() throws {
        let fm = FileManager.default, closed = engines.folder.appending(path: "closed")
        try engines.writeInBoth("kept", "")
        try fm.createDirectory(at: closed, withIntermediateDirectories: true)
        try Data(#"{"keep": {"topic": "Kept", "tags": []}}"#.utf8).write(to: closed.appending(path: "topics.json"))
        let topics = engines.data("swift").appending(path: "topics.json")
        try fm.createSymbolicLink(at: topics, withDestinationURL: closed.appending(path: "topics.json"))
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: closed.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: closed.path) }
        let moves = Data(#"[{"key": "a", "topic": "New", "auto": false}]"#.utf8)
        XCTAssertThrowsError(try SetTopic.run(moves, home: engines.swiftHome()))
        XCTAssertNoThrow(try fm.destinationOfSymbolicLink(atPath: topics.path))
    }

    func testALinkWaitingUnderTheTemporaryNameIsNotWrittenThrough() throws {
        try engines.writeInBoth("topics.json", "{}")
        let victim = engines.folder.appending(path: "victim"), data = engines.data("swift")
        try Data("mine".utf8).write(to: victim)
        try FileManager.default.createSymbolicLink(at: data.appending(path: "topics.json.tmp"), withDestinationURL: victim)
        try SetTopic.run(Data(#"[{"key": "a", "topic": "New", "auto": false}]"#.utf8), home: engines.swiftHome())
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "mine")
        let written = data.appending(path: "topics.json")
        XCTAssertTrue(try String(contentsOf: written, encoding: .utf8).contains("New"))
        let mode = try FileManager.default.attributesOfItem(atPath: written.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }

    /// The classifier of an update rewrites the same file: without the lock one of the two writes is lost.
    func testAMoveWaitsForWhoeverIsWritingTheTopics() async throws {
        try engines.writeInBoth("topics.json", "{}")
        let data = engines.data("swift"), home = try engines.swiftHome()
        let lock = open(data.path + ".topics.lock", O_WRONLY | O_CREAT, 0o600)
        XCTAssertEqual(flock(lock, LOCK_EX), 0)
        let move = Task.detached { try SetTopic.run(Data(#"[{"key": "a", "topic": "New", "auto": false}]"#.utf8), home: home) }
        try await Task.sleep(for: .milliseconds(300))
        let topics = data.appending(path: "topics.json")
        XCTAssertEqual(try String(contentsOf: topics, encoding: .utf8), "{}")
        try Data(#"{"other": {"topic": "Theirs", "tags": []}}"#.utf8).write(to: topics)
        close(lock)
        try await move.value
        let after = try String(contentsOf: topics, encoding: .utf8)
        XCTAssertTrue(after.contains("Theirs") && after.contains("New"))
    }
}
