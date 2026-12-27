import AppKit
import CoreText
import Foundation
import PDFKit
import Testing

/// A reader's notes go into the only copy of a book: none of them may be lost on the way.
/// One test at a time: the app quits in one of them, and every NoteBook there is hears of it.
@Suite(.serialized) @MainActor struct NoteSavingTests {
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

        /// Starts a save, and returns while the file is being written.
        @MainActor func beginSaving() async -> Task<Void, Never> {
            let saving = Task { await notes.save() }
            while notes.saving == .changed { await Task.yield() }
            return saving
        }

        @MainActor func saved(_ work: (Desk) throws -> Void) async throws {
            try work(self)
            await notes.save()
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

    /// A mark as other programs and earlier versions leave it: without a name of its own.
    private struct Mark {
        var type = PDFAnnotationSubtype.highlight
        var colour = NoteColour.yellow
        var words: String?
    }

    /// Puts marks into the file, all in the same place.
    private func put(_ marks: Mark...) throws {
        let document = try #require(PDFDocument(url: file)), page = try #require(document.page(at: 0))
        for mark in marks {
            let note = PDFAnnotation(bounds: CGRect(x: 40, y: 595, width: 120, height: 20), forType: mark.type, withProperties: nil)
            note.color = mark.colour.ink
            note.contents = mark.words
            if mark.type == .ink {
                let line = NSBezierPath()
                line.move(to: CGPoint(x: 2, y: 2))
                line.line(to: CGPoint(x: 100, y: 15))
                note.add(line)
            }
            page.addAnnotation(note)
        }
        let made = folder.appending(path: "made.pdf")
        #expect(document.write(to: made))
        _ = try FileManager.default.replaceItemAt(file, withItemAt: made)
    }

    private func marks() throws -> [PDFAnnotation] {
        try #require(PDFDocument(url: file)?.page(at: 0)).annotations.filter { NoteKind.isNote($0.type ?? "") }
    }

    private func isGreen(_ note: PDFAnnotation) -> Bool {
        let colour = note.color.usingColorSpace(.sRGB)
        return (colour?.greenComponent ?? 0) > (colour?.redComponent ?? 1)
    }

    @Test("A new colour in one window leaves the words another one wrote on the note")
    func colourOnly() async throws {
        try await Desk(file).saved { try $0.mark(page: 1, saying: "old words") }
        let first = Desk(file), second = Desk(file)
        first.notes.show(try #require(first.notes.lines.first?.note))
        first.notes.write("a long new comment")
        first.notes.close()
        await first.notes.save()
        second.notes.show(try #require(second.notes.lines.first?.note))
        second.notes.tint(.green)
        second.notes.close()
        await second.notes.save()
        #expect(try onDisk() == ["a long new comment"])
        #expect(try marks().map(isGreen) == [true])
    }

    @Test("Of two marks in one place, the one taken off is the one that goes")
    func twinTakenOff() async throws {
        try put(Mark(), Mark(colour: .green))
        let desk = Desk(file)
        desk.notes.show(try #require(desk.notes.lines.map(\.note).first(where: isGreen)))
        desk.notes.remove()
        await desk.notes.save()
        #expect(try marks().map(isGreen) == [false])
    }

    @Test("Of two marks in one place, the one written on while the file is being saved keeps to itself")
    func twinWrittenOn() async throws {
        try put(Mark(words: "twin A"), Mark(words: "twin B"))
        let desk = Desk(file)
        let note = try #require(desk.notes.lines.first { $0.text == "twin B" }?.note)
        desk.notes.show(note)
        desk.notes.write("B1")
        desk.notes.close()
        let saving = await desk.beginSaving()
        desk.notes.show(note)
        desk.notes.write("twin B")  // back to what the file had before
        desk.notes.close()
        await saving.value
        await desk.notes.save()
        #expect(try onDisk() == ["twin A", "twin B"])
    }

    @Test("Quitting while a mark is being taken off does not take off the other one in its place")
    func quitWhileTakingOff() async throws {
        try put(Mark(words: "to stay"), Mark(words: "to go"))
        let desk = Desk(file)
        desk.notes.show(try #require(desk.notes.lines.first { $0.text == "to go" }?.note))
        desk.notes.remove()
        let saving = await desk.beginSaving()
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        await saving.value
        #expect(try onDisk() == ["to stay"])
    }

    @Test("Words on a drawing that another window took off are kept, without an empty drawing")
    func drawingGone() async throws {
        try put(Mark(type: .ink, words: "drawn"))
        let first = Desk(file), second = Desk(file)
        first.notes.show(try #require(first.notes.lines.first?.note))
        first.notes.remove()
        await first.notes.save()
        second.notes.show(try #require(second.notes.lines.first?.note))
        second.notes.write("about the drawing")
        second.notes.close()
        await second.notes.save()
        #expect(try marks().map { [$0.type, $0.contents] } == [["Text", "about the drawing"]])
    }

    @Test("A note that was stuck, and left empty, leaves nothing to save")
    func leftEmpty() throws {
        let desk = Desk(file)
        desk.notes.isPlacing = true
        desk.notes.click(CGPoint(x: 250, y: 350))
        desk.notes.write("a")
        desk.notes.write("")
        desk.notes.close()
        #expect(desk.notes.lines.isEmpty)
        #expect(desk.notes.saving == .clean)
    }

    @Test("A mark that two windows take off does not take the other one in its place with it")
    func twinTakenOffTwice() async throws {
        try put(Mark(words: "to stay"), Mark(words: "to go"))
        for desk in [Desk(file), Desk(file)] {
            desk.notes.show(try #require(desk.notes.lines.first { $0.text == "to go" }?.note))
            desk.notes.remove()
            await desk.notes.save()
        }
        #expect(try onDisk() == ["to stay"])
    }

    @Test("Words on a mark that another window took off are not put on the other one in its place")
    func twinGone() async throws {
        try put(Mark(words: "A"), Mark(words: "B"))
        let first = Desk(file), second = Desk(file)
        first.notes.show(try #require(first.notes.lines.first { $0.text == "A" }?.note))
        first.notes.remove()
        await first.notes.save()
        second.notes.show(try #require(second.notes.lines.first { $0.text == "A" }?.note))
        second.notes.write("more on A")
        second.notes.close()
        await second.notes.save()
        #expect(try onDisk() == ["B", "more on A"])
    }

    @Test("Two marks that are alike in everything are still two, each written on in its own window")
    func alikeInTwoWindows() async throws {
        try put(Mark(), Mark())
        let desks = [Desk(file), Desk(file)]
        for (number, desk) in desks.enumerated() {
            desk.notes.show(desk.notes.lines[number].note)
            desk.notes.write("words \(number)")
            desk.notes.close()
            await desk.notes.save()
        }
        #expect(try onDisk() == ["words 0", "words 1"])
    }

    @Test("Of two marks alike in everything one is taken off, and what is written on the other stays", arguments: 1...8)
    func alikeInOneWindow(_: Int) async throws {
        try put(Mark(), Mark())
        let desk = Desk(file)
        let (one, other) = (desk.notes.lines[0].note, desk.notes.lines[1].note)
        desk.notes.show(one)
        desk.notes.remove()
        desk.notes.show(other)
        desk.notes.write("stays")
        desk.notes.close()
        await desk.notes.save()
        #expect(try onDisk() == ["stays"])
    }

    @Test("A new note whose words are taken out again before it is saved is gone")
    func newAndEmptied() throws {
        let desk = Desk(file)
        desk.notes.isPlacing = true
        desk.notes.click(CGPoint(x: 250, y: 350))
        desk.notes.write("a")
        desk.notes.close()
        desk.notes.show(try #require(desk.notes.lines.first?.note))
        desk.notes.write("")
        desk.notes.close()
        #expect(desk.notes.lines.isEmpty)
    }

    @Test("Looking at an empty note does not take it off, nor what another window wrote on it")
    func emptyNoteLookedAt() async throws {
        try put(Mark(type: .text))
        let first = Desk(file), second = Desk(file)
        first.notes.show(try #require(first.notes.lines.first?.note))
        first.notes.write("written since")
        first.notes.close()
        await first.notes.save()
        second.notes.show(try #require(second.notes.lines.first?.note))
        second.notes.tint(.green)
        second.notes.close()
        await second.notes.save()
        #expect(try onDisk() == ["written since"])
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
        let saving = await desk.beginSaving()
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
