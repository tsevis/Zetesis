import CryptoKit
import XCTest

/// One library and two homes with the same files in them: the Python engine works in one, the Swift engine in
/// the other, and what they leave behind is compared byte for byte.
struct TwoEngines {
    struct PythonFailed: Error { let status: Int32, said: String }

    private static let engine = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Engine")
    private static let pythonCandidates = ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]

    let folder: URL, library: URL
    /// The library's id, as the Python engine has it.
    private(set) var id = ""
    var extra: [String: String] = [:]

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "zetesis-engines-\(UUID().uuidString)")
        library = folder.appending(path: "Library")
        for made in [library, home("python"), home("swift")] {
            try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
        }
        id = try python(["-c", "import config; print(config.LIBRARY_ID, end='')"])
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    func home(_ name: String) -> URL { folder.appending(path: name) }

    func support(_ name: String) -> URL { home(name).appending(path: "Library/Application Support/Zetesis") }

    func environment(_ name: String) -> [String: String] {
        ["HOME": home(name).path, "ZETESIS_LIBRARY": library.path, "PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8",
         "PYTHONDONTWRITEBYTECODE": "1"].merging(extra) { $1 }
    }

    /// Where the library's working data lives, in either home.
    func data(_ name: String) -> URL { support(name).appending(path: id) }

    func writeInBoth(_ path: String, _ text: String) throws {
        for name in ["python", "swift"] {
            let file = data(name).appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
    }

    func assertSame(_ path: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let theirs = try Data(contentsOf: data("python").appending(path: path))
        let ours = try Data(contentsOf: data("swift").appending(path: path))
        XCTAssertEqual(String(decoding: ours, as: UTF8.self), String(decoding: theirs, as: UTF8.self), path, file: file, line: line)
        XCTAssertEqual(ours, theirs, "\(path), byte for byte", file: file, line: line)
    }

    /// Runs a script of the Python engine, or Python code after "-c", in the Python engine's home.
    @discardableResult
    func python(_ arguments: [String], input: String = "") throws -> String {
        let given = folder.appending(path: "input-\(UUID().uuidString)")
        try Data(input.utf8).write(to: given)
        let process = Process(), out = Pipe()
        let found = try XCTUnwrap(Self.pythonCandidates.first { FileManager.default.isExecutableFile(atPath: $0) })
        process.executableURL = URL(filePath: found)
        process.arguments = arguments.map { $0.hasSuffix(".py") ? Self.engine.appending(path: $0).path : $0 }
        process.environment = environment("python").merging(["PYTHONPATH": Self.engine.path]) { $1 }
        process.standardInput = try FileHandle(forReadingFrom: given)
        process.standardOutput = out
        process.standardError = out
        try process.run()
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw PythonFailed(status: process.terminationStatus, said: said) }
        return said
    }

    func swiftHome() throws -> EngineHome { try EngineHome(environment: environment("swift")) }

    // MARK: A library to read

    func put(_ path: String, _ text: String) throws { try put(path, Data(text.utf8)) }

    func put(_ path: String, _ data: Data) throws {
        let file = library.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
    }

    /// Stand-ins for poppler and djvulibre that print a file as it is, so a test decides what a book says.
    mutating func useStandInTools(_ names: [String] = ["pdftotext", "pdfinfo", "djvutxt"]) throws {
        let bin = folder.appending(path: "bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let scripts = ["pdftotext": "cat \"$4\"", "pdfinfo": "cat \"$3.info\"", "djvutxt": "cat \"$1\""]
        for name in names {
            let tool = bin.appending(path: name)
            try Data("#!/bin/sh\n\(scripts[name] ?? "exit 1")\n".utf8).write(to: tool)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        }
        extra["PATH"] = "\(bin.path):/usr/bin:/bin"
    }

    /// The Swift engine's home becomes a copy of the Python engine's, times and all.
    func copyPythonHome() throws {
        try FileManager.default.removeItem(at: home("swift"))
        let copy = Process()
        copy.executableURL = URL(filePath: "/bin/cp")
        copy.arguments = ["-Rp", home("python").path, home("swift").path]
        try copy.run()
        copy.waitUntilExit()
        XCTAssertEqual(copy.terminationStatus, 0)
    }

    static func cacheName(_ key: String) -> String {
        String(Insecure.SHA1.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16))
    }
}
