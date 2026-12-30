import XCTest

final class NotedTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws { engines = try TwoEngines() }
    override func tearDown() { engines.remove() }

    private struct Case {
        let key: String, files: [String], signature: String
        var hasCache = true
    }

    func testTheSameBooksKeepTheirTextAsWithPython() throws {
        let outside = engines.folder.appending(path: "outside.pdf"), added = engines.folder.appending(path: "Added")
        try Data("0123456789".utf8).write(to: outside)
        try FileManager.default.createDirectory(at: added, withIntermediateDirectories: true)
        try Data("0123456789".utf8).write(to: added.appending(path: "x.pdf"))
        for name in ["a.pdf", "b.pdf", "Τέχνη ά.pdf"] {
            try Data("0123456789".utf8).write(to: engines.library.appending(path: name))
        }
        try FileManager.default.createSymbolicLink(at: engines.library.appending(path: "out.pdf"), withDestinationURL: outside)
        try FileManager.default.createSymbolicLink(at: engines.library.appending(path: "in.pdf"),
                                                   withDestinationURL: engines.library.appending(path: "a.pdf"))
        try FileManager.default.createSymbolicLink(atPath: engines.library.appending(path: "loop.pdf").path, withDestinationPath: "loop.pdf")
        let folders = try JSONEncoder().encode(["Shelf": added.path])
        engines.extra["ZETESIS_FOLDERS"] = String(decoding: folders, as: UTF8.self)

        let cases = [
            Case(key: "accepted", files: ["a.pdf"], signature: #"[["a.pdf", 7]]"#),
            Case(key: "Ιστορι\u{301}α", files: ["Τέχνη ά.pdf", "b.pdf"], signature: #"[["Τέχνη ά.pdf", 7], ["b.pdf", 10]]"#),
            Case(key: "other size", files: ["a.pdf"], signature: #"[["a.pdf", 8]]"#),
            Case(key: "two changed", files: ["a.pdf", "b.pdf"], signature: #"[["a.pdf", 7], ["b.pdf", 7]]"#),
            Case(key: "gained a file", files: ["a.pdf", "b.pdf"], signature: #"[["a.pdf", 7]]"#),
            Case(key: "a file gone", files: ["a.pdf", "gone.pdf"], signature: #"[["a.pdf", 7]]"#),
            Case(key: "cut short", files: ["a.pdf"], signature: #"{"retry": 1, "attempts": 1, "of": [["a.pdf", 7]]}"#),
            Case(key: "broken", files: ["a.pdf"], signature: #"[["a.pdf", "#),
            Case(key: "no cache", files: ["a.pdf"], signature: #"[["a.pdf", 7]]"#, hasCache: false),
            Case(key: "leads out", files: ["out.pdf", "a.pdf"], signature: #"[["a.pdf", 7]]"#),
            Case(key: "leads in", files: ["in.pdf", "loop.pdf"], signature: #"[["in.pdf", 7]]"#),
            Case(key: "added folder", files: ["Shelf/x.pdf"], signature: #"[["Shelf/x.pdf", 7]]"#),
            Case(key: "not asked", files: ["a.pdf"], signature: #"[["a.pdf", 7]]"#),
        ]
        let books = cases.map { ["key": $0.key, "files": $0.files, "md": [String]()] as [String: Any] }
        try engines.writeInBoth("inventory.json", String(decoding: JSONSerialization.data(withJSONObject: books), as: UTF8.self))
        for one in cases {
            let name = TwoEngines.cacheName(one.key)
            try engines.writeInBoth("text/\(name).sig", one.signature)
            if one.hasCache { try engines.writeInBoth("text/\(name).jsonl", "") }
        }
        let asked = cases.dropLast().map { ["key": $0.key, "before": 7] as [String: Any] }
        let input = String(decoding: try JSONSerialization.data(withJSONObject: asked), as: UTF8.self)
        try engines.python(["noted.py"], input: input)
        try Noted.run(Data(input.utf8), home: engines.swiftHome())

        for one in cases { try engines.assertSame("text/\(TwoEngines.cacheName(one.key)).sig") }
        // Two engines that both did nothing would agree as well.
        for key in ["accepted", "Ιστορι\u{301}α", "a file gone", "leads out", "leads in", "added folder"] {
            let sig = engines.data("swift").appending(path: "text/\(TwoEngines.cacheName(key)).sig")
            XCTAssertFalse(try String(contentsOf: sig, encoding: .utf8).contains(" 7]"), key)
        }
    }
}
