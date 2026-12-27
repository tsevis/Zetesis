import CoreText
import Foundation
import PDFKit
import Testing

/// A reader's notes go into the only copy of a book: none of them may be lost on the way.
@MainActor struct NoteSavingTests {
    private let folder: URL
    private var file: URL { folder.appending(path: "Book.pdf") }

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "notes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.makeBook(at: folder.appending(path: "Book.pdf"), pages: 2)
    }

    private static func makeBook(at url: URL, pages: Int) throws {
        var box = CGRect(x: 0, y: 0, width: 500, height: 700)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        for number in 1...pages {
            context.beginPDFPage(nil)
            let words = NSAttributedString(string: "Words of page \(number)", attributes: [.font: NSFont.systemFont(ofSize: 14)])
            context.textPosition = CGPoint(x: 40, y: 600)
            CTLineDraw(CTLineCreateWithAttributedString(words), context)
            context.endPDFPage()
        }
        context.closePDF()
    }

    /// A reader's window on the book, without the window.
    private struct Desk {
        let notes: NoteBook
        let view: PDFView

        @MainActor init(_ file: URL, notes: NoteBook = NoteBook()) {
            self.notes = notes
            view = PDFView(frame: CGRect(x: 0, y: 0, width: 500, height: 700))
            view.document = PDFDocument(url: file)
            notes.attach(view, file: file)
        }

        /// Marks the words of a page and writes on the mark.
        @MainActor func mark(page: Int, saying text: String) throws {
            let page = try #require(view.document?.page(at: page - 1))
            view.setCurrentSelection(page.selection(for: page.bounds(for: .mediaBox)), animate: false)
            notes.mark(.yellow, writing: true)
            notes.write(text)
            notes.close()
        }
    }

    private func onDisk() throws -> [String] {
        let document = try #require(PDFDocument(url: file))
        return (0..<document.pageCount).flatMap { document.page(at: $0)?.annotations ?? [] }
            .filter { NoteKind.isNote($0.type ?? "") }.map { $0.contents ?? "" }.sorted()
    }

    @Test("Two windows on one book keep each other's notes")
    func twoWindows() async throws {
        let first = Desk(file), second = Desk(file)
        try first.mark(page: 1, saying: "from the first")
        await first.notes.save()
        try second.mark(page: 1, saying: "from the second")
        await second.notes.save()
        #expect(try onDisk() == ["from the first", "from the second"])
    }

    @Test("Notes that could not be written are still there, and are written, once the disk is back")
    func diskReturns() async throws {
        let desk = Desk(file)
        try desk.mark(page: 2, saying: "while it was away")
        let away = folder.appendingPathExtension("away")
        try FileManager.default.moveItem(at: folder, to: away)
        await desk.notes.save()
        #expect(desk.notes.saving == .failed)
        try FileManager.default.moveItem(at: away, to: folder)
        // The reader opens the file anew once it is there again.
        let again = Desk(file, notes: desk.notes)
        #expect(again.notes.lines.map(\.text) == ["while it was away"])
        await again.notes.save()
        #expect(try onDisk() == ["while it was away"])
    }

    @Test("A save that failed is tried again without another change")
    func triedAgain() async throws {
        let desk = Desk(file)
        try desk.mark(page: 1, saying: "try again")
        let away = folder.appendingPathExtension("away")
        try FileManager.default.moveItem(at: folder, to: away)
        await desk.notes.save()
        try FileManager.default.moveItem(at: away, to: folder)
        await desk.notes.save()
        #expect(try onDisk() == ["try again"])
        #expect(desk.notes.saving == .clean)
    }

    @Test("What is written on a note while the file is being saved is saved too")
    func whileSaving() async throws {
        let desk = Desk(file)
        try desk.mark(page: 1, saying: "before")
        let saving = Task { await desk.notes.save() }
        while desk.notes.saving != .saving { await Task.yield() }
        desk.notes.show(try #require(desk.notes.lines.first?.note))
        desk.notes.write("before and after")
        desk.notes.close()
        await saving.value
        await desk.notes.save()
        #expect(try onDisk() == ["before and after"])
    }

    @Test("A note taken off in one window goes, and nothing else of the file with it")
    func takenOff() async throws {
        let first = Desk(file)
        try first.mark(page: 1, saying: "to go")
        await first.notes.save()
        let second = Desk(file)
        try first.mark(page: 2, saying: "to stay")
        await first.notes.save()
        second.notes.show(try #require(second.notes.lines.first?.note))
        second.notes.remove()
        await second.notes.save()
        #expect(try onDisk() == ["to stay"])
    }

    @Test("A file that has become another book is left as it is")
    func anotherBook() async throws {
        let desk = Desk(file)
        try desk.mark(page: 2, saying: "not for this one")
        try FileManager.default.removeItem(at: file)
        try Self.makeBook(at: file, pages: 5)
        let before = try Data(contentsOf: file)
        await desk.notes.save()
        #expect(try Data(contentsOf: file) == before)
        #expect(desk.notes.saving == .failed)
    }
}
