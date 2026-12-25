import CoreGraphics
import Foundation
import Testing

struct NoteTests {
    @Test("A publisher's links and form fields are not a reader's notes")
    func whatCounts() {
        #expect(!NoteKind.isNote("Link"))
        #expect(!NoteKind.isNote("Widget"))
        #expect(!NoteKind.isNote("Popup"))
        #expect(NoteKind.isNote("Highlight"))
        #expect(NoteKind.isNote("Text"))
    }

    @Test("A mark over two lines is one box with the corners of each line, as other readers draw it")
    func corners() {
        let lines = [CGRect(x: 10, y: 100, width: 200, height: 12), CGRect(x: 10, y: 86, width: 120, height: 12)]
        let box = NoteKind.bounds(of: lines)
        #expect(box == CGRect(x: 10, y: 86, width: 200, height: 26))
        #expect(NoteKind.corners(of: lines, in: box) == [
            CGPoint(x: 0, y: 26), CGPoint(x: 200, y: 26), CGPoint(x: 0, y: 14), CGPoint(x: 200, y: 14),
            CGPoint(x: 0, y: 12), CGPoint(x: 120, y: 12), CGPoint(x: 0, y: 0), CGPoint(x: 120, y: 0),
        ])
    }

    @Test("A count is forgotten when the file is no longer the one that was counted")
    func tally() {
        let then = Date(timeIntervalSince1970: 1_000), later = Date(timeIntervalSince1970: 2_000)
        let tally = NoteTally().with("a/book", bytes: 500, modified: then, notes: 3)
        #expect(tally.notes(of: "a/book", bytes: 500, modified: then) == 3)
        #expect(tally.notes(of: "a/book", bytes: 512, modified: later) == nil)
        #expect(tally.notes(of: "another", bytes: 500, modified: then) == nil)
    }
}
