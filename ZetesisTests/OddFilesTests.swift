import CoreGraphics
import Foundation
import SQLite3
import Testing

/// Files that no program should have made, and an index that cannot be read: the app looks at them and goes on.
struct OddFilesTests {
    private static let image = ("/Type/XObject/Subtype/Image/Width 1200/Height 1600/BitsPerComponent 8/ColorSpace/DeviceGray", "\0")
    private static let whole = "q 600 0 0 800 0 0 cm /I Do Q"

    /// A PDF of one page of 600 by 800, with a form F and a picture I to draw.
    private func book(page: String, form: String, formHas: String = "") throws -> URL {
        let streams = [("", page), ("/Type/XObject/Subtype/Form/BBox[0 0 600 800]\(formHas)", form), Self.image]
        let objects = ["<</Type/Catalog/Pages 2 0 R>>", "<</Type/Pages/Kids[3 0 R]/Count 1>>",
                       "<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 800]/Contents 4 0 R/Resources<</XObject<</F 5 0 R/I 6 0 R>>>>>>"]
            + streams.map { "<<\($0)/Length \($1.utf8.count)>>\nstream\n\($1)\nendstream" }
        var file = "%PDF-1.4\n", places: [Int] = []
        for (n, object) in objects.enumerated() {
            places.append(file.utf8.count)
            file += "\(n + 1) 0 obj\n\(object)\nendobj\n"
        }
        let table = file.utf8.count
        file += "xref\n0 \(places.count + 1)\n0000000000 65535 f \n" + places.map { String(format: "%010d 00000 n \n", $0) }.joined()
        file += "trailer<</Size \(places.count + 1)/Root 1 0 R>>\nstartxref\n\(table)\n%%EOF"
        let url = FileManager.default.temporaryDirectory.appending(path: "odd-\(UUID().uuidString).pdf")
        try Data(file.utf8).write(to: url)
        return url
    }

    private func survey(page: String, form: String, formHas: String = "") throws -> PageImages {
        let url = try book(page: page, form: form, formHas: formHas)
        defer { try? FileManager.default.removeItem(at: url) }
        return PageImages.survey(try #require(CGPDFDocument(url as CFURL)?.page(at: 1)))
    }

    @Test func aFormThatPutsBackMoreThanItSetAsideLeavesThePageAsItWas() throws {
        let found = try survey(page: "q /F Do Q \(Self.whole)", form: "Q Q Q")
        #expect(abs(found.cover - 1) < 0.001)
    }

    /// Taken for a page set from text, a scan would be the copy to keep.
    @Test func aScanInsideAFormIsFound() throws {
        let found = try survey(page: "/F Do", form: "q 600 0 0 800 0 0 cm /J Do Q", formHas: "/Resources<</XObject<</J 6 0 R>>>>")
        #expect(abs(found.cover - 1) < 0.001)
        #expect(abs(found.dpi - 144) < 0.1)
    }

    @Test func aFormThatDrawsItselfIsNotFollowedForEver() throws {
        let found = try survey(page: "/F Do", form: Self.whole + String(repeating: " /F Do", count: 12),
                               formHas: "/Resources<</XObject<</F 5 0 R/I 6 0 R>>>>")
        #expect(found.cover >= 1 && found.cover <= 1000)
    }

    @Test func aPictureOfImpossibleFinenessIsStillAScan() throws {
        let squeeze = String(repeating: "0.000001 0 0 100000000 0 0 cm ", count: 3)
        let url = try book(page: "\(squeeze)/I Do", form: "")
        defer { try? FileManager.default.removeItem(at: url) }
        let facts = try #require(CopyInspector.facts(of: url, indexedPages: 1))
        #expect(facts.dpi != nil)
    }

    /// The same name with its accents in one letter or in two: two files to the disk, two books to the engine, one
    /// word to Swift.
    @Test func twoBooksWhoseNamesDifferOnlyInHowAccentsAreWrittenHaveAVectorEach() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "odd-\(UUID().uuidString).db")
        defer { try? FileManager.default.removeItem(at: file) }
        let keys = ["Μάρκος".precomposedStringWithCanonicalMapping, "Μάρκος".decomposedStringWithCanonicalMapping]
        var db: OpaquePointer?
        #expect(sqlite3_open(file.path, &db) == SQLITE_OK)
        let blob = TestVectors.blob((0..<VectorSearch.dims).map { Float($0 % 7) }).map { String(format: "%02x", $0) }.joined()
        let rows = keys.map { "('\($0)', x'\(blob)')" }.joined(separator: ",")
        #expect(sqlite3_exec(db, "CREATE TABLE book_vectors(key TEXT PRIMARY KEY, v BLOB); INSERT INTO book_vectors VALUES \(rows)", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)
        let books = keys.enumerated().map { n, key in
            Book(id: Int64(n + 1), key: key, title: key, author: "", topic: "t", tags: [], autoTopic: false,
                 files: [], markdown: [], folder: nil, images: 0, pages: 1, added: .distantPast)
        }
        #expect(try BookVectorStore.load(file, books: books).ids.sorted() == [1, 2])
    }

    @Test func aBookNoPageOfWhichCouldBeReadHasNoFirstPage() {
        #expect(!SpokenBook(count: 0) { _ in nil }.holds(1))
        #expect(SpokenBook(count: 2) { _ in nil }.holds(2))
    }
}
