import PDFKit
import XCTest

/// The files given away must not say where the books are, must keep every passage, and must show the matched words.
@MainActor
final class SearchRecordTests: XCTestCase {
    private func book(_ id: Int64, _ title: String) -> Book {
        Book(id: id, key: "\(id)", title: title, author: "Lee", topic: "", tags: [], autoTopic: false, files: ["Private/\(id).pdf"],
             markdown: [], folder: nil, images: 0, pages: 100, added: .distantPast)
    }

    private func record(books count: Int64 = 2, library: URL? = nil) async throws -> SearchRecord {
        let hits = (1...count).map { BookHit(book: book($0, "Gold & <light> \($0)"), pages: 5, score: 1, matchesWords: $0 == 1) }
        let outcome = SearchOutcome(text: "gold", query: "gold", titleMatches: [], hits: hits, elapsed: 0, meaningPages: nil)
        return try await SearchRecord.build(outcome: outcome, hits: hits, titleMatches: [book(1, "again"), book(99, "Only its title")], scope: nil, library: library) { id in
            [PageHit(id: id, page: 12, source: "pdf", images: [], snippet: Snippet(marked: "the \u{02}gold\u{03} &\n cubes of \(id)"))]
        }
    }

    func testNoFileIsNamedUnlessAsked() async throws {
        let record = try await record()
        let pdf = try XCTUnwrap(PDFDocument(data: SearchPDF(record: record).data())?.string)
        for text in [record.html, String(decoding: try record.json(), as: UTF8.self), pdf] {
            XCTAssertFalse(text.contains("Private"))
            XCTAssertTrue(text.contains("cubes of 2") && text.contains("Only its title"), text)
        }
        let kept = try await self.record(library: URL(filePath: "/Volumes/Books"))
        XCTAssertEqual(kept.books[0].files, ["/Volumes/Books/Private/1.pdf"])
    }

    func testABookIsListedOnceAndSaysHowItWasFound() async throws {
        let books = try await record().books
        XCTAssertEqual(books.map(\.by), ["words", "meaning", "title"])
        XCTAssertEqual(books[0].passages, [.init(kind: "page", place: 12, text: "the gold & cubes of 1", matches: ["gold"])])
    }

    func testTheWebPageMarksTheWordsAndEscapesTheRest() async throws {
        let html = try await record().html
        XCTAssertTrue(html.contains("<h2>Gold &amp; &lt;light&gt; 1</h2>"))
        XCTAssertTrue(html.contains("the <mark>gold</mark> &amp; cubes"))
    }

    func testALongSearchKeepsEveryBook() async throws {
        let long = try await record(books: 150)
        let pdf = try XCTUnwrap(PDFDocument(data: SearchPDF(record: long).data()))
        XCTAssertGreaterThan(pdf.pageCount, 5)
        XCTAssertEqual(pdf.string?.components(separatedBy: "cubes of").count, 151)
    }
}
