import Foundation
import Testing

/// The door to the internet: where it lets out to, and what it lets in. Nothing here goes out: names that end in
/// ".invalid" belong to nobody, and lead nowhere.
struct OpenWebTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "web-\(UUID().uuidString)", directoryHint: .isDirectory)

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    @Test("A place that is not one of the services is never asked, whatever its name begins with",
          arguments: ["https://foreign.invalid/a", "https://openlibrary.org.foreign.invalid/a", "https://openlibrary.org@foreign.invalid/a"])
    func foreign(_ text: String) async throws {
        let web = OpenWeb(folder: folder), address = try #require(URL(string: text))
        web.open()
        await #expect { try await web.data(at: address) } throws: { error in
            if case OpenWeb.Failure.foreign = error { true } else { false }
        }
    }

    @Test("What came and is no PDF does not take the place of the file that is there")
    func notAPDF() throws {
        let came = folder.appending(path: "came"), target = folder.appending(path: "Book.pdf"), files = FileManager.default
        try Data("%PDF-1.7 theirs".utf8).write(to: target)
        try Data("<html>Not found</html>".utf8).write(to: came)
        #expect { try OpenWeb.keep(came, at: target) } throws: { error in
            if case OpenWeb.Failure.notPDF = error { true } else { false }
        }
        #expect(try Data(contentsOf: target) == Data("%PDF-1.7 theirs".utf8))

        try Data("%PDF-1.7 new".utf8).write(to: came)
        try OpenWeb.keep(came, at: target)
        #expect(try Data(contentsOf: target) == Data("%PDF-1.7 new".utf8))
        #expect(try target.resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties != nil)
        #expect(try files.contentsOfDirectory(atPath: folder.path).sorted() == ["Book.pdf", "came"])
    }
}
