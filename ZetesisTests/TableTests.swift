import CoreGraphics
import Foundation
import Testing

struct TableTests {
    private func book(_ id: Int64, _ author: String = "") -> Book {
        Book(id: id, key: "\(id)", title: "\(id)", author: author, topic: "Lace", tags: [], autoTopic: false, files: [], markdown: [],
             folder: nil, images: 0, pages: 100, added: .distantPast)
    }

    private func report(_ cited: [(Int64, [Int64])], copies: [[Int64]]) -> LibraryReport {
        LibraryReport(missing: [], cited: cited.map { .init(book: $0.0, by: $0.1, publisher: "", year: "") },
                      duplicates: copies.map { .init(kind: .edition, books: $0) })
    }

    /// Catches a copy that sits alone because the report names citations by another file of the same book, a book that
    /// sits on two sides at once, and two copies of one companion side by side.
    @Test func aBookMeetsItsCompanyWhicheverCopyIsAskedFor() {
        let books = Dictionary(uniqueKeysWithValues: [book(1, "Peter Stevens"), book(2, "Stevens, Peter"), book(3), book(4), book(5), book(6),
                                                      book(7, "Peter Stevens")].map { ($0.id, $0) })
        let report = report([(1, [3, 4, 5]), (6, [2])], copies: [[1, 2], [4, 5]])
        let company = Company.of(2, among: books, report: report, alike: [1, 6, 3, 7])
        #expect(company[.leansOn] == [6])
        #expect(company[.leansOnIt] == [3, 4])
        #expect(company[.author] == [7])
        #expect(company[.alike].isEmpty)
        #expect(company.copies == 1)
    }

    /// Catches books laid one over the other, off the table or over its words, and a floor that ends inside the window.
    @Test(arguments: [CGSize(width: 2346, height: 1270), CGSize(width: 900, height: 640), CGSize(width: 620, height: 1300), CGSize(width: 3000, height: 700)])
    func everyBookHasAPlaceOfItsOwn(room: CGSize) {
        let table = RoundTable(room: room, top: 52)
        let books = Company.Side.allCases.flatMap { side in (0..<RoundTable.seats).map { table.box(side, $0, of: RoundTable.seats) } } + [table.hostBox]
        let words = Company.Side.allCases.map(table.words) + [table.name]
        for (n, one) in (books + words).enumerated() {
            for other in (books + words)[(n + 1)...] { #expect(!one.insetBy(dx: 0.5, dy: 0.5).intersects(other), "\(one) \(other)") }
            for (x, y) in [(one.minX, one.minY), (one.maxX, one.maxY), (one.minX, one.maxY), (one.maxX, one.minY)] {
                #expect(hypot(x - table.centre.x, y - table.centre.y) < table.radius)
            }
        }
        #expect(table.photograph.insetBy(dx: -0.5, dy: -0.5).contains(CGRect(origin: .zero, size: room)))
    }
}
