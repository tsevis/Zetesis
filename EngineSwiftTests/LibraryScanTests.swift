import XCTest

final class LibraryScanTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws { engines = try TwoEngines() }
    override func tearDown() { engines.remove() }

    /// Both engines look through the library; what they write and whether they call it changed must agree.
    @discardableResult
    private func scanWithBoth(full: Bool = false, line: UInt = #line) throws -> Bool {
        let code = "import update; print(update.refresh_inventory(\(full ? "True" : "False")), end='')"
        let theirs = try engines.python(["-c", code])
        let ours = try LibraryScan.refresh(home: engines.swiftHome(), full: full)
        XCTAssertEqual(ours ? "True" : "False", theirs, line: line)
        try engines.assertSame("inventory.json", line: line)
        try engines.assertSame("dirs.json", line: line)
        return ours
    }

    private static let files = [
        "The Orders (Vitruvius).pdf", "The Orders (Vitruvius).epub", "The Orders (Vitruvius)/book.md", "The Orders (Vitruvius)/1.jpg",
        "The Orders (Vitruvius)/2.PNG", "The Orders (Vitruvius)/README.md", "No author ().pdf", "Loose.md", "notes.txt",
        // Titles two books share, a folder with a word of the author, one with none.
        "Art/African Textiles (Yee, Chiang) ().pdf", "Art/African Textiles (Newark).pdf", "Art/African Textiles (Chiang Yee)/a.md",
        "Art/African Textiles (Somebody Else)/a.md", "Elsewhere/African Textiles (Newark)/deep/b.md",
        // Greek: accents in either form, capitals whose last letter is another in small letters.
        "Τέχνη/ΙΣΤΟΡΙΑ ΤΗΣ ΤΕΧΝΗΣ (Γομπρίχ).pdf", "Τέχνη/ιστορια της τεχνης (Γομπρίχ)/α.md", "Τέχνη/Ιστορία της Τέχνης (Γκόμπριτς).djvu",
        "Τέχνη/Μορφη\u{301} (Κλέε).pdf", "Τέχνη/Μορφή (Κλέε)/x.md", "Τέχνη/Ελύτης, Άξιον Εστί.docx", "Кобзар (Тарас Шевченко).rtf",
        // Folders of a converter: cut short, with a mark, and one of its machine folders.
        "md/A very long title that was cut-0123456789ab-verified/a.md", "A very long title that was cut short (Author).pdf",
        "md/The Orders (Vitruvius)-0123456789ab-balanced/a.md", "md/Orphan of nobody/o.md", "md/Orphan of nobody/machine/m.md",
        // Text files: a few are books, many are the pages of a scan, some come with a download.
        "Texts/one.txt", "Texts/License.txt", "Texts/CHECKSUMS.txt", "Dump/1.txt", "Dump/2.txt", "Dump/3.txt", "Dump/4.txt", "Dump/5.txt",
        "Dump/6.txt", "Mixed/t.txt", "Mixed/t.md",
        // Names that punctuation, dots and brackets make hard.
        "Odd/v1.2 (a) (b).pdf", "Odd/(only author).pdf", "Odd/ spaced  ( x ) .pdf", "Odd/dots...pdf", "Odd/½ ² ٣ _x_.pdf", "Odd/a (b (c)).epub",
        "Odd/UPPER.PDF", "Odd/not a book.jpg", "Odd/no extension", ".hidden.pdf", ".hidden/x.pdf", "scan_jp2/x.pdf", "_Duplicates/copy.pdf",
        "_Topics/Art/x.pdf", "Σ/ΟΔΟΣ.pdf", "Σ/οδος/x.md", "Same/İstanbul ı.pdf", "Same/istanbul i/x.md",
    ]

    func testTheInventoryIsTheOnePythonMakes() throws {
        for file in Self.files { try engines.put(file, "text") }
        XCTAssertTrue(try scanWithBoth())
        XCTAssertFalse(try scanWithBoth())
        try engines.put("Art/New one (Someone).pdf", "text")
        try FileManager.default.removeItem(at: engines.library.appending(path: "Τέχνη"))
        XCTAssertTrue(try scanWithBoth())
    }

    func testLinksAndAddedFoldersAreReadAsPythonReadsThem() throws {
        let fm = FileManager.default, added = engines.folder.appending(path: "Added")
        try fm.createDirectory(at: added.appending(path: "in"), withIntermediateDirectories: true)
        for name in ["loose.txt", "in/b.pdf", "loose.md"] { try Data("x".utf8).write(to: added.appending(path: name)) }
        try Data("x".utf8).write(to: engines.folder.appending(path: "secret.pdf"))
        try engines.put("Papers/hidden by the name.pdf", "x")
        try engines.put("a.pdf", "x")
        let links = ["out.pdf": engines.folder.appending(path: "secret.pdf"), "in.pdf": engines.library.appending(path: "a.pdf"),
                     "gone.pdf": engines.folder.appending(path: "nowhere"), "folder.pdf": added, "folder": added]
        for (name, target) in links { try fm.createSymbolicLink(at: engines.library.appending(path: name), withDestinationURL: target) }
        engines.extra["ZETESIS_FOLDERS"] = #"{"Papers": "\#(added.path)", "Away": "/nowhere/at all"}"#
        try scanWithBoth()
    }

    func testAFolderThatCannotBeReadKeepsItsBooks() throws {
        let fm = FileManager.default, closed = engines.library.appending(path: "Closed")
        for name in ["Closed/a.pdf", "Closed/in/b.pdf", "open.pdf"] { try engines.put(name, "x") }
        // Old enough that the listing is kept with its time.
        for folder in [closed.appending(path: "in"), closed, engines.library] {
            try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -100)], ofItemAtPath: folder.path)
        }
        try scanWithBoth()
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: closed.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed.path) }
        XCTAssertFalse(try scanWithBoth())
    }

    func testALibraryThatLosesItsBooksAtOnceKeepsItsInventory() throws {
        for n in 0..<50 { try engines.put("book \(n).pdf", "x") }
        try scanWithBoth()
        for n in 0..<40 { try FileManager.default.removeItem(at: engines.library.appending(path: "book \(n).pdf")) }
        let before = try Data(contentsOf: engines.data("swift").appending(path: "inventory.json"))
        XCTAssertThrowsError(try LibraryScan.refresh(home: engines.swiftHome(), full: false))
        XCTAssertEqual(try Data(contentsOf: engines.data("swift").appending(path: "inventory.json")), before)
        XCTAssertTrue(try scanWithBoth(full: true))
    }
}
