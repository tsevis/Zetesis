import XCTest

final class HandedOutTests: XCTestCase {
    /// A link that only programs that know links can paste.
    func testACopiedLinkIsPastedAsTextToo() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let address = try XCTUnwrap(URL(string: "zetesis://book?title=A&page=12"))
        HandedOut.write(address, to: board)
        XCTAssertEqual(board.string(forType: .string), address.absoluteString)
        XCTAssertEqual(NSURL(from: board) as URL?, address)
    }

    /// Dropped on the desktop, the copy was called "PDF document".
    func testADraggedBookKeepsItsName() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "Μια Τέχνη (Κάποιος) ().txt")
        try Data("x".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertEqual(HandedOut.file(file)?.suggestedName, "Μια Τέχνη (Κάποιος) ()")
    }
}
