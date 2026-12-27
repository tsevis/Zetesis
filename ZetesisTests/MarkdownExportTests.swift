import XCTest

/// A book found only by meaning has no page with the words: an export that counts its nearest pages as
/// "pages with matches" tells the reader the words are there when they are not.
@MainActor
final class MarkdownExportTests: XCTestCase {
    private func book(_ id: Int64) -> Book {
        Book(id: id, key: "\(id)", title: "Book \(id)", author: "", topic: "", tags: [], autoTopic: false, files: [],
             markdown: [], folder: nil, images: 0, pages: 100, added: .distantPast)
    }

    func testBooksFoundOnlyByMeaningAreNotCountedAsMatches() async throws {
        let hits = [BookHit(book: book(1), pages: 5, score: 2, matchesWords: true),
                    BookHit(book: book(2), pages: 3, score: 1, matchesWords: false)]
        let outcome = SearchOutcome(text: "q", query: "q", titleMatches: [], hits: hits, elapsed: 0,
                                    meaningPages: [2: [10, 11, 12]])
        let text = try await MarkdownExport.build(outcome: outcome, hits: hits, titleMatches: [], scope: nil,
                                                  library: URL(filePath: "/tmp/library")) { _ in [] }
        XCTAssertTrue(text.contains("Books with matches: 1 · matching pages: 5"), text)
        XCTAssertTrue(text.contains("Found by meaning only: 1"), text)
        XCTAssertTrue(text.contains("**Pages with matches:** 5"), text)
        XCTAssertTrue(text.contains("**Nearest pages by meaning:** 3"), text)
    }

    /// A Markdown file is made to be passed on: unless asked, it must not say where the books are on this Mac.
    func testFilesAreNamedOnlyWhenAsked() async throws {
        let found = Book(id: 1, key: "1", title: "Book 1", author: "", topic: "", tags: [], autoTopic: false,
                         files: ["Book 1.pdf"], markdown: [], folder: nil, images: 0, pages: 100, added: .distantPast)
        let hits = [BookHit(book: found, pages: 5, score: 2, matchesWords: true)]
        let outcome = SearchOutcome(text: "q", query: "q", titleMatches: [found], hits: hits, elapsed: 0, meaningPages: [:])
        func export(_ library: URL?) async throws -> String {
            try await MarkdownExport.build(outcome: outcome, hits: hits, titleMatches: [found], scope: nil,
                                           library: library) { _ in [] }
        }
        let passedOn = try await export(nil)
        XCTAssertFalse(passedOn.contains("file:"), passedOn)
        XCTAssertFalse(passedOn.contains("Files:"), passedOn)
        XCTAssertTrue(passedOn.contains("- Book 1 ·"), passedOn)
        let kept = try await export(URL(filePath: "/Users/someone/Books"))
        XCTAssertTrue(kept.contains("](file:///Users/someone/Books/Book%201.pdf)"), kept)
    }

    /// The index names a book of an added folder by that folder's name, which is no folder on the disk.
    func testABookOfAnAddedFolderIsLinkedWhereItIs() async throws {
        let found = Book(id: 1, key: "Papers/One", title: "One", author: "", topic: "", tags: [], autoTopic: false,
                         files: ["Papers/One.pdf"], markdown: [], folder: nil, images: 0, pages: 1, added: .distantPast)
        let outcome = SearchOutcome(text: "q", query: "q", titleMatches: [found], hits: [], elapsed: 0, meaningPages: [:])
        let text = try await MarkdownExport.build(outcome: outcome, hits: [], titleMatches: [found], scope: nil,
                                                  library: URL(filePath: "/Books"), folders: ["Papers": "/Volumes/More/"]) { _ in [] }
        XCTAssertTrue(text.contains("](file:///Volumes/More/One.pdf)"), text)
        let asked = try XCTUnwrap(Sibling.Asked(try XCTUnwrap(URL(string: "zetesis://book?title=Other&author=X&file=/Volumes/More/One.pdf"))))
        XCTAssertEqual(asked.find(in: [found], library: URL(filePath: "/Books"), folders: ["Papers": "/Volumes/More/"])?.id, 1)
    }
}
