import XCTest

/// The updates while the app is closed. A stand-in for launchctl writes down what it is asked, and one for the engine
/// that it was started, so nothing of the person's own Mac changes.
final class BackgroundUpdatesTests: XCTestCase {
    private var engines: TwoEngines!
    private var records: URL { engines.support("swift").appending(path: "Updates") }
    private var agents: URL { engines.home("swift").appending(path: "Library/LaunchAgents") }

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools([])
        try engines.putTool("launchctl", "echo \"$@\" >> \"$HOME/asked\"")
        engines.extra.merge(["ZETESIS_TOPIC_FOLDERS": "1", "ZETESIS_SEMANTIC": "", "SECRET": "not to be kept"]) { $1 }
    }
    override func tearDown() { engines.remove() }

    private func record(_ id: String) throws -> [String: String] {
        try JSONDecoder().decode(BackgroundUpdates.Record.self, from: Data(contentsOf: records.appending(path: "\(id).json"))).environment
    }

    /// Another library had an agent of an older version: it must go on being kept, and the old agent must end.
    func testTheLibrariesOfOlderAgentsAreTakenOver() throws {
        let other = engines.folder.appending(path: "Other"), theirs = try EngineHome(environment: ["HOME": engines.home("swift").path, "ZETESIS_LIBRARY": other.path])
        let old = agents.appending(path: "com.tsevis.zetesis.update.\(theirs.libraryID).plist"), strange = agents.appending(path: "com.somebody.else.plist")
        for folder in [agents, other] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let agent: NSDictionary = ["Label": "x", "EnvironmentVariables": ["ZETESIS_LIBRARY": other.path, "ZETESIS_SEMANTIC": "1"]]
        for file in [old, strange] { try agent.write(to: file) }

        XCTAssertEqual(try engines.runProgram(["watch"]).status, 0)
        XCTAssertEqual(try record(theirs.libraryID)["ZETESIS_SEMANTIC"], "1")
        let ours = try record(engines.id)
        XCTAssertEqual(ours.keys.sorted(), ["PATH", "ZETESIS_LIBRARY", "ZETESIS_TOPIC_FOLDERS"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.path), "it works until macOS allowed the new one")

        XCTAssertEqual(try engines.runProgram(["retire-agents"]).status, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: strange.path))
        XCTAssertEqual(try String(contentsOf: engines.home("swift").appending(path: "asked"), encoding: .utf8),
                       "bootout gui/\(getuid())/com.tsevis.zetesis.update.\(theirs.libraryID)\n")
        XCTAssertEqual(try engines.runProgram(["unwatch"]).status, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: records.path))
    }

    // MARK: The watch

    /// Runs the watch on a thread of its own, with a program that notes when it was started and by what it ended.
    private func watching(_ work: (_ started: () -> Int, _ log: () -> String) throws -> Void) throws {
        let log = engines.folder.appending(path: "log")
        try Data().write(to: log)
        try engines.putTool("engine", "trap 'echo stopped >> \"\(log.path)\"; exit 0' TERM\necho \"started $1\" >> \"\(log.path)\"\nn=0; while [ -f \"\(engines.folder.path)/busy\" ] && [ $n -lt 200 ]; do sleep 0.05; n=$((n+1)); done")
        let goesOn = Flag(), ended = expectation(description: "the watch ended")
        let home = engines.home("swift").path, program = PosixPath(engines.folder.path) / "bin/engine"
        Thread { try? LibraryWatch(person: home, program: program, tick: 0.1).run { goesOn.value }; ended.fulfill() }.start()
        let said = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        defer { goesOn.value = false; wait(for: [ended], timeout: 10) }
        try work({ said().components(separatedBy: "started update").count - 1 }, said)
    }

    private func eventually(_ what: String, _ isSo: () -> Bool) {
        for _ in 0..<160 where !isSo() { usleep(50_000) }
        XCTAssertTrue(isSo(), what)
    }

    /// As the app does while a library is open in it (Zetesis/Services/OpenLibraryLock.swift).
    private func open(_ library: URL) throws -> FileHandle {
        let file = Darwin.open(engines.support("swift").appending(path: "app.lock").path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        XCTAssertEqual(flock(file, LOCK_EX | LOCK_NB), 0)
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        try handle.write(contentsOf: Data(library.path.utf8))
        return handle
    }

    func testABookStartsAnUpdateAndTheEnginesOwnFilesDoNot() throws {
        XCTAssertEqual(try engines.runProgram(["watch"]).status, 0)
        try watching { started, _ in
            eventually("what changed before the Mac started") { started() == 1 }
            usleep(1_500_000)
            for own in ["_SEARCH/x.json", "_Topics/Art/x"] { try engines.put(own, "ours") }
            usleep(2_500_000)
            XCTAssertEqual(started(), 1, "or every update would start another")
            try engines.put("Deep/In/Book.pdf", "new")
            eventually("a new book") { started() == 2 }
        }
    }

    /// A disk comes back with no word from FSEvents about what changed on it: here the folder above is moved, as quietly.
    func testALibraryWhoseDiskIsBackIsUpdated() throws {
        let disk = engines.folder.appending(path: "Disk"), away = engines.folder.appending(path: "Away")
        try FileManager.default.createDirectory(at: disk.appending(path: "Books"), withIntermediateDirectories: true)
        engines.extra["ZETESIS_LIBRARY"] = disk.appending(path: "Books").path
        XCTAssertEqual(try engines.runProgram(["watch"]).status, 0)
        try watching { started, _ in
            eventually("at the start") { started() == 1 }
            usleep(1_500_000)
            try FileManager.default.moveItem(at: disk, to: away)
            usleep(1_500_000)
            XCTAssertEqual(started(), 1)
            try FileManager.default.moveItem(at: away, to: disk)
            eventually("the disk is back") { started() == 2 }
        }
    }

    /// The app shows new books only from its own updates: while a library is open in it, they are not the watch's.
    func testTheWatchLeavesALibraryToTheAppAndLosesNoChange() throws {
        XCTAssertEqual(try engines.runProgram(["watch"]).status, 0)
        try Data().write(to: engines.folder.appending(path: "busy"))
        try watching { started, log in
            eventually("the update began") { started() == 1 }
            let app = try open(engines.library)
            eventually("it gave way to the app") { log().contains("stopped") }
            try engines.put("Book.pdf", "new")
            usleep(2_500_000)
            XCTAssertEqual(started(), 1)
            try app.close()
            eventually("the app was closed before it saw to the book") { started() == 2 }
        }
    }

    /// Updates of another program: the change waits for them.
    func testAChangeWaitsForAnUpdateThatRuns() throws {
        XCTAssertEqual(try engines.runProgram(["watch"]).status, 0)
        let home = try engines.swiftHome()
        try watching { started, _ in
            _ = try FileLock.unlessHeld(home.updateLock) {
                usleep(1_000_000)
                XCTAssertEqual(started(), 0)
            }
            eventually("after it") { started() == 1 }
        }
    }

    /// A watch that crashed cannot stop its update, and the app would find the library taken for hours.
    func testAnUpdateEndsWithTheWatchThatStartedIt() throws {
        try engines.put("Book.pdf", "new")
        let engine = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appending(path: "zetesis-engine").path
        let shell = Process(), pid = engines.folder.appending(path: "pid")
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", "\"\(engine)\" update --watched & echo $! > \"\(pid.path)\"; sleep 2; kill -9 $$"]
        shell.environment = engines.environment("swift")
        (shell.standardOutput, shell.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice)
        try shell.run()
        shell.waitUntilExit()
        let update = try XCTUnwrap(pid_t(String(contentsOf: pid, encoding: .utf8).trimmingCharacters(in: .newlines)))
        defer { kill(update, SIGKILL) }
        eventually("it ended") { kill(update, 0) != 0 }
    }

    /// Whoever can write a record must not choose what else the updates run with.
    func testARecordSaysOnlyWhatTheAppMayChoose() throws {
        let record = BackgroundUpdates.Record(environment: ["ZETESIS_LIBRARY": "/L", "PATH": "/evil", "DYLD_INSERT_LIBRARIES": "/evil"])
        XCTAssertEqual(record.allowed.keys.sorted(), ["PATH", "ZETESIS_LIBRARY"])
        XCTAssertFalse(try XCTUnwrap(record.allowed["PATH"]).contains("evil"))
    }

    func testTheWatchEndsWhenTheAppIsReplaced() throws {
        let program = PosixPath(engines.folder.path) / "bin/engine", ended = expectation(description: "ended")
        try engines.putTool("engine", "exit 0")
        let home = engines.home("swift").path
        Thread { try? LibraryWatch(person: home, program: program, tick: 0.1).run(); ended.fulfill() }.start()
        usleep(500_000)
        try engines.putTool("newer", "exit 0")
        XCTAssertEqual(rename(program.parent.text + "/newer", program.text), 0)
        wait(for: [ended], timeout: 5)
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var isTrue = true
    var value: Bool {
        get { lock.withLock { isTrue } }
        set { lock.withLock { isTrue = newValue } }
    }
}
