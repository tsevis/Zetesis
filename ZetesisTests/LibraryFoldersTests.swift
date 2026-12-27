import XCTest

final class LibraryFoldersTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "zetesis-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func make(_ names: String...) throws {
        for name in names {
            let file = folder.appending(path: name)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: file)
        }
    }

    /// A MOBI beside its PDF is already readable: offering to convert it would make the book twice.
    func testOnlyBooksWithoutAReadableCopyAreOfferedForConversion() throws {
        try make("a.pdf", "a.mobi", "sub/b.fb2", "c.MOBI", "d.epub", "d.pdf", "e.azw3", "notes.txt", "_Topics/z.pdf")
        let survey = FolderSurvey(of: folder, readsDjVu: true)
        XCTAssertEqual(survey.ready, ["pdf": 2])
        XCTAssertEqual(Set(survey.convertible.map(\.lastPathComponent)), ["b.fb2", "c.MOBI"])
        XCTAssertEqual(survey.unreadable, 1)
    }

    /// The copies that were not kept are not books of the library: counted, they would be offered for conversion again.
    func testCopiesThatWereNotKeptAreNotSurveyed() throws {
        try make("a.pdf", "_Duplicates/a copy.pdf", "_Duplicates/old.mobi")
        let survey = FolderSurvey(of: folder, readsDjVu: true)
        XCTAssertEqual(survey.ready, ["pdf": 1])
        XCTAssertEqual(survey.convertible, [])
    }

    func testDjVuGoesToBibliotecaOnAMacThatCannotReadIt() throws {
        try make("old.djvu")
        XCTAssertEqual(FolderSurvey(of: folder, readsDjVu: true).readyCount, 1)
        XCTAssertEqual(FolderSurvey(of: folder, readsDjVu: false).convertible.map(\.lastPathComponent), ["old.djvu"])
    }

    /// Two folders of one name would give two books one key, and one of them would vanish.
    func testFoldersOfOneNameAreToldApart() {
        let first = FolderNames.adding(URL(filePath: "/a/Books"), to: [:], taken: [])
        let second = FolderNames.adding(URL(filePath: "/b/Books"), to: first, taken: [])
        XCTAssertEqual(second, ["Books": "/a/Books", "Books 2": "/b/Books"])
        XCTAssertEqual(FolderNames.adding(URL(filePath: "/a/Books"), to: [:], taken: ["Books"]), ["Books 2": "/a/Books"])
    }

    func testAPathOfAnAddedFolderIsFoundThere() {
        let library = URL(filePath: "/main"), folders = ["Papers": "/disk/Papers"]
        XCTAssertEqual(FolderNames.url("Papers/x/y.pdf", in: library, folders: folders).path, "/disk/Papers/x/y.pdf")
        XCTAssertEqual(FolderNames.url("Papers of 1900/y.pdf", in: library, folders: folders).path, "/main/Papers of 1900/y.pdf")
    }

    func testAFolderInsideAnotherIsNotAddedTwice() {
        let books = URL(filePath: "/disk/Books")
        XCTAssertEqual(FolderNames.overlapping(URL(filePath: "/disk/Books/Art"), with: [books]), books)
        XCTAssertEqual(FolderNames.overlapping(URL(filePath: "/disk"), with: [books]), books)
        XCTAssertNil(FolderNames.overlapping(URL(filePath: "/disk/Books 2"), with: [books]))
    }
}
