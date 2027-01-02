import Foundation
import Testing

/// Pages are drawn by a program of their own, which a page can hold or bring down without harm to the app.
final class PageArtistTests {
    private final class Here {}
    private let folder = FileManager.default.temporaryDirectory.appending(path: "artist-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let artist = PageArtist(program: Bundle(for: Here.self).bundleURL.deletingLastPathComponent().appending(path: "zetesis-draw"), seconds: 1)

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    /// Pages of 600 by 800, each with its own content; `forms` are drawn by name, and each may draw the next.
    private func book(_ pages: [String], forms: [String] = []) throws -> URL {
        let first = 3 + pages.count * 2
        func names(after form: Int) -> String { "/Resources<</XObject<<" + forms.indices.filter { $0 > form }.map { "/F\($0) \(first + $0) 0 R" }.joined() + ">>>>" }
        func stream(_ has: String, _ text: String) -> String { "<<\(has)/Length \(text.utf8.count)>>\nstream\n\(text)\nendstream" }
        let objects = ["<</Type/Catalog/Pages 2 0 R>>",
                       "<</Type/Pages/Kids[\(pages.indices.map { "\(3 + $0 * 2) 0 R" }.joined(separator: " "))]/Count \(pages.count)>>"]
            + pages.indices.flatMap { ["<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 800]/Contents \(4 + $0 * 2) 0 R\(names(after: -1))>>", stream("", pages[$0])] }
            + forms.indices.map { stream("/Type/XObject/Subtype/Form/BBox[0 0 600 800]\(names(after: $0))", forms[$0]) }
        var file = "%PDF-1.4\n", places: [Int] = []
        for (n, object) in objects.enumerated() {
            places.append(file.utf8.count)
            file += "\(n + 1) 0 obj\n\(object)\nendobj\n"
        }
        let table = file.utf8.count
        file += "xref\n0 \(places.count + 1)\n0000000000 65535 f \n" + places.map { String(format: "%010d 00000 n \n", $0) }.joined()
        file += "trailer<</Size \(places.count + 1)/Root 1 0 R>>\nstartxref\n\(table)\n%%EOF"
        let url = folder.appending(path: "a book \(UUID().uuidString).pdf")
        try Data(file.utf8).write(to: url)
        return url
    }

    private func colour(_ page: DrawnPage) -> [UInt8] { Array(page.pixels[page.pixels.startIndex..<page.pixels.startIndex + 3]) }

    @Test func pagesComeInTheOrderTheyWereAskedFor() throws {
        let file = try book(["1 0 0 rg 0 0 600 800 re f", "0 0 1 rg 0 0 600 800 re f"])
        var drawn: [DrawnPage?] = []
        try artist.pages([2, 1], of: file, side: 80) { drawn.append($0) }
        let pages = drawn.compactMap(\.self)
        #expect(pages.map(\.width) == [60, 60] && pages.map(\.height) == [80, 80] && pages.map(\.points) == [800, 800])
        #expect(pages.map { $0.image?.width } == [60, 60])
        #expect(pages.map(colour).map { $0[2] > $0[0] } == [true, false])
    }

    /// The first page is white paper, the second is the cover.
    @Test func aCoverIsFoundBehindABlankPage() throws {
        let found = try artist.cover(of: book(["", "0.1 0.4 0.2 rg 0 0 600 800 re f"]), side: 80)
        #expect(try #require(found.page).points == 800)
        #expect(try artist.cover(of: book([""]), side: 80).page == nil)
    }

    /// Forms that draw one another sixty times over, four deep, would hold whoever draws them for minutes.
    @Test(.timeLimit(.minutes(1))) func aPageThatTakesForEverIsGivenUpAndThoseBeforeItAreKept() throws {
        let many = { (next: Int) in String(repeating: "/F\(next) Do ", count: 60) }
        let file = try book(["1 0 0 rg 0 0 600 800 re f", many(0)], forms: [many(1), many(2), many(3), "0 0 600 800 re f"])
        var drawn = 0
        #expect(throws: PageArtist.Trouble.file) { try artist.pages([1, 2, 1], of: file, side: 640) { _ in drawn += 1 } }
        #expect(drawn == 1)
    }

    /// A book is not to lose its cover for good because the program was not there.
    @Test func aFileIsBlamedOnlyForWhatItDid() throws {
        let notes = folder.appending(path: "notes.pdf")
        try Data("no book".utf8).write(to: notes)
        #expect(throws: PageArtist.Trouble.file) { try artist.cover(of: notes, side: 80) }
        for program in [folder.appending(path: "gone"), URL(filePath: "/usr/bin/true")] {
            #expect(throws: PageArtist.Trouble.notTried) { try PageArtist(program: program).cover(of: notes, side: 80) }
        }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: notes.path)
        #expect(throws: PageArtist.Trouble.notTried) { try artist.cover(of: notes, side: 80) }
    }
}
