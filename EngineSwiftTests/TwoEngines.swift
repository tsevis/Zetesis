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

    func putTool(_ name: String, _ script: String) throws {
        let tool = folder.appending(path: "bin/\(name)")
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: tool)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
    }

    /// A stand-in for the app's reader of pictures. For x.pdf it says what x.pdf.said has, with its arguments in place of
    /// ARGS, or x.pdf.<n> for each page it is asked for, and ends as x.pdf.err and x.pdf.status say.
    mutating func useStandInReader() throws {
        try putTool("reader", #"""
            f="$1"; shift
            pages=""; previous=""
            for a in "$@"; do [ "$previous" = --pages ] && pages="$a"; previous="$a"; done
            if [ -n "$pages" ]; then
                echo "$(basename "$f") $pages" >> "$HOME/asked"
                for n in $(echo "$pages" | tr , ' '); do cat "$f.$n"; done
            else
                sed "s|ARGS|$*|" "$f.said"
            fi
            cat "$f.err" >&2 2>/dev/null
            exit "$(cat "$f.status" 2>/dev/null || echo 0)"
            """#)
        extra["ZETESIS_OCR"] = folder.appending(path: "bin/reader").path
    }

    /// A stand-in for llama-server, which asks for its key, refuses a text with REFUSE in it and ends at one with DIE.
    /// Texts are like one another by the words they share, or not at all.
    mutating func useStandInServer(byWords: Bool = false) throws {
        let python = try XCTUnwrap(Self.pythonCandidates.first { FileManager.default.isExecutableFile(atPath: $0) })
        let server = folder.appending(path: "bin/server.py")
        try Data(#"""
            #!\#(python)
            import functools, hashlib, json, os, random, re, sys
            from http.server import BaseHTTPRequestHandler, HTTPServer
            @functools.cache
            def of_word(w):
                r = random.Random(hashlib.sha1(w.encode()).digest())
                return [r.gauss(0, 1) for _ in range(1024)]
            class Handler(BaseHTTPRequestHandler):
                def answer(self, status, body=b"{}"):
                    self.send_response(status); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
                def do_GET(self): self.answer(200)
                def do_POST(self):
                    texts = json.loads(self.rfile.read(int(self.headers["Content-Length"])))["input"]
                    if self.headers["Authorization"] != "Bearer " + os.environ["LLAMA_API_KEY"]: return self.answer(401)
                    if any("DIE" in t for t in texts): os._exit(1)
                    if any("REFUSE" in t for t in texts): return self.answer(500)
                    def vector(t):
                        if \#(byWords ? "True" : "False"): return [sum(c) for c in zip(*map(of_word, sorted(set(re.findall(r"[^\W\d_]{4,}", t.lower())) or {"-"})))]
                        r = random.Random(hashlib.sha1(t.encode()).digest())
                        return [r.gauss(0, 1) * 10 ** r.randint(-9, 0) for _ in range(1024)]
                    data = [{"index": i, "embedding": vector(t)} for i, t in enumerate(texts)]
                    self.answer(200, json.dumps({"data": data[::-1]}).encode())
                def log_message(self, *_): pass
            HTTPServer(("127.0.0.1", int(sys.argv[sys.argv.index("--port") + 1])), Handler).serve_forever()
            """#.utf8).write(to: server)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: server.path)
        try putTool("llama-server", "exec '\(server.path)' \"$@\"")
        let model = folder.appending(path: "model.gguf")
        try Data().write(to: model)
        extra["ZETESIS_LLAMA_SERVER"] = folder.appending(path: "bin/llama-server").path
        extra["ZETESIS_EMBED_MODEL"] = model.path
    }

    func removeInBoth(_ path: String) throws {
        for name in ["python", "swift"] { try FileManager.default.removeItem(at: data(name).appending(path: path)) }
    }

    /// The text of every book, and the notes beside it, which hold nothing else of their own than when they were made.
    func assertSameText(file: StaticString = #filePath, line: UInt = #line) throws {
        func texts(_ name: String) throws -> [String: String] {
            let folder = data(name).appending(path: "text")
            return try Dictionary(uniqueKeysWithValues: FileManager.default.contentsOfDirectory(atPath: folder.path).map { file in
                let text = String(decoding: try Data(contentsOf: folder.appending(path: file)), as: UTF8.self)
                // When it was, and the words of an error, which are each language's own.
                return (file, text.replacing(#/"at": [0-9.]+/#, with: "at").replacing(#/"error": "[A-Za-z]+: [^"]*"/#, with: "error"))
            })
        }
        let ours = try texts("swift"), theirs = try texts("python")
        XCTAssertEqual(ours.keys.sorted(), theirs.keys.sorted(), file: file, line: line)
        for (name, text) in theirs { XCTAssertEqual(ours[name].map { Data($0.utf8) }, Data(text.utf8), "\(name): \(ours[name]?.prefix(300) ?? "") | \(text.prefix(300))", file: file, line: line) }
    }

    // MARK: The Swift engine as a program

    func startProgram(_ arguments: [String], output: FileHandle) throws -> Process {
        let process = Process()
        process.executableURL = Bundle(for: ProgramTests.self).bundleURL.deletingLastPathComponent().appending(path: "zetesis-engine")
        process.arguments = arguments
        process.environment = environment("swift")
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        return process
    }

    func runProgram(_ arguments: [String]) throws -> (status: Int32, said: String) {
        let out = Pipe(), process = try startProgram(arguments, output: out.fileHandleForWriting)
        try out.fileHandleForWriting.close()
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, said)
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

    /// Both homes with the library's books in the index, as Python makes it.
    func indexLibrary(_ then: String = "pass") throws {
        try python(["-c", "import update, extract, build_index; update.refresh_inventory(); extract.main(); build_index.main(); \(then)"])
        try copyPythonHome()
    }

    /// A file beside the index, but for when it was made.
    func made(_ name: String, by engine: String) throws -> String {
        let text = String(decoding: try Data(contentsOf: support(engine).appending(path: "\(id).\(name)")), as: UTF8.self)
        return text.replacing(#/"made": [0-9.]+/#, with: "made")
    }

    /// Python code that looks at what the Swift engine left.
    func lookAtSwift(_ code: String) throws -> String { try python(["-c", "import os; os.environ['HOME'] = '\(home("swift").path)'\n\(code)"]) }

    static func cacheName(_ key: String) -> String {
        String(Insecure.SHA1.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16))
    }
}
