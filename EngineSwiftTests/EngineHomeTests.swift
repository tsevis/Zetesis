import XCTest

/// The library's id names its index and its data: a path read another way would start an empty library.
final class EngineHomeTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws { engines = try TwoEngines() }
    override func tearDown() { engines.remove() }

    private func assertSamePlace(_ library: String, line: UInt = #line) throws {
        engines.extra["ZETESIS_LIBRARY"] = library
        let theirs = try engines.python(["-c", "import config; print(config.LIBRARY_ID, config.DATA, sep='\\n', end='')"])
        let ours = try engines.swiftHome()
        XCTAssertEqual("\(ours.libraryID)\n\(ours.data)".replacingOccurrences(of: "/swift/", with: "/python/"), theirs, line: line)
    }

    func testALibraryIsTheOnePythonKnows() throws {
        let fm = FileManager.default, root = engines.folder.path
        try fm.createDirectory(atPath: root + "/Library/Βιβλι\u{301}α/in", withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: root + "/link", withDestinationPath: "Library/../Library/Βιβλι\u{301}α")
        try fm.createSymbolicLink(atPath: root + "/loop", withDestinationPath: "loop")
        for path in ["/Library", "/Library//Βιβλι\u{301}α/", "/link/in", "/link/./in/..", "/LIBRARY", "/gone/away", "/loop/in"] {
            try assertSamePlace(root + path)
        }
        engines.extra["HOME"] = engines.home("python").path  // one home, or "~" is two libraries
        try assertSamePlace("~/Books")
    }

    func testAnOlderVersionsDataInTheLibraryIsUsedOnlyWhenThisMacMadeIt() throws {
        let legacy = engines.library.appending(path: "_SEARCH")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        try assertSamePlace(engines.library.path)
        let id = try engines.swiftHome().libraryID
        for name in ["python", "swift"] {
            try FileManager.default.createDirectory(at: engines.support(name), withIntermediateDirectories: true)
            try Data().write(to: engines.support(name).appending(path: "\(id)-20260101-000000.db"))
        }
        try assertSamePlace(engines.library.path)
        XCTAssertTrue(try engines.swiftHome().data.hasSuffix("/_SEARCH"))
    }

    func testNoLibraryIsRefused() {
        XCTAssertThrowsError(try EngineHome(environment: ["HOME": "/tmp"]))
    }
}
