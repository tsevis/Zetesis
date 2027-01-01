import Foundation
import PDFKit
import Testing

/// What happens to the book when something comes in between while its notes are saved.
@MainActor struct NoteKeepingTests {
    let folder: URL, drafts: NoteDrafts
    var file: URL { folder.appending(path: "Book.pdf") }

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "notes-\(UUID().uuidString)")
        drafts = NoteDrafts(folder: folder.appending(path: "Under way"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let book = PDFDocument()
        book.insert(PDFPage(), at: 0)
        #expect(book.write(to: file))
    }

    private func note(_ words: String, at y: CGFloat) -> PDFAnnotation {
        let note = PDFAnnotation(bounds: CGRect(x: 40, y: y, width: 20, height: 20), forType: .text, withProperties: nil)
        note.contents = words
        return note
    }

    /// The change that puts a new note in the book.
    private func adding(_ words: String) throws -> [NoteChange] {
        let document = try #require(PDFDocument(url: file)), page = try #require(document.page(at: 0)), made = note(words, at: 100)
        page.addAnnotation(made)
        var journal = NoteJournal()
        journal.add(made)
        return withExtendedLifetime(document) { journal.batch.changes }
    }

    private func onDisk() throws -> [String] {
        try #require(PDFDocument(url: file)?.page(at: 0)).annotations.filter { NoteKind.isNote($0.type ?? "") }.compactMap(\.contents).sorted()
    }

    /// What is beside the book, hidden or not.
    private func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0 != "Under way" }.sorted() }

    @Test("What another program writes in the book at the last moment is not lost")
    func writtenMeanwhile() throws {
        var isDone = false
        _ = try NoteSaver.write(adding("ours"), pages: 1, to: file, drafts: drafts) {
            guard !isDone, let document = PDFDocument(url: file) else { return }
            isDone = true
            document.page(at: 0)?.addAnnotation(note("theirs", at: 300))
            #expect(document.write(to: file))
        }
        #expect(try onDisk() == ["ours", "theirs"])
        #expect(try names() == ["Book.pdf"])
    }

    @Test("Notes do not go into another book that took this one's place, and the person is told that it is another")
    func anotherBook() throws {
        let changes = try adding("ours"), other = PDFDocument()
        for page in 0..<2 { other.insert(PDFPage(), at: page) }
        #expect(other.write(to: file))
        let before = try Data(contentsOf: file)
        #expect { try NoteSaver.write(changes, pages: 1, to: file, drafts: drafts) } throws: { error in
            if case NoteSaver.Failure.anotherBook = error { true } else { false }
        }
        #expect(try Data(contentsOf: file) == before)
        #expect(try names() == ["Book.pdf"])
    }

    @Test("The book keeps its dates of birth, its rights and its tags")
    func keepsItsFacts() throws {
        let born = Date(timeIntervalSince1970: 1_000_000_000), files = FileManager.default
        try files.setAttributes([.creationDate: born, .posixPermissions: 0o640], ofItemAtPath: file.path)
        #expect(setxattr(file.path, "com.tsevis.test", "x", 1, 0, 0) == 0)
        _ = try NoteSaver.write(adding("ours"), pages: 1, to: file, drafts: drafts)
        let facts = try files.attributesOfItem(atPath: file.path)
        #expect(facts[.creationDate] as? Date == born)
        #expect(facts[.posixPermissions] as? Int == 0o640)
        #expect(getxattr(file.path, "com.tsevis.test", nil, 0, 0, 0) == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: drafts.folder.path).isEmpty)
    }

    /// As the files are when the app is killed: the entry is there and nobody holds it.
    private func die(_ work: NoteDrafts.Work) throws {
        try FileManager.default.createDirectory(at: drafts.folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(work).write(to: drafts.folder.appending(path: "\(UUID().uuidString).json"))
    }

    @Test("A save that was cut short leaves nothing beside the book")
    func cutShort() throws {
        let work = NoteDrafts.Work(file, stamp: try #require(NoteCounter.Stamp(of: file))), book = try Data(contentsOf: file)
        try Data("half a book".utf8).write(to: work.draft)
        try die(work)
        drafts.clear()
        #expect(try names() == ["Book.pdf"])
        #expect(try Data(contentsOf: file) == book)
    }

    @Test("A book that was left under its other name only comes back")
    func cutShortHalfway() throws {
        let work = NoteDrafts.Work(file, stamp: try #require(NoteCounter.Stamp(of: file))), book = try Data(contentsOf: file)
        try FileManager.default.moveItem(at: file, to: work.old)
        try Data("the new one".utf8).write(to: work.draft)
        try die(work)
        drafts.clear()
        #expect(try names() == ["Book.pdf"])
        #expect(try Data(contentsOf: file) == book)
    }

    @Test("The files of a save that goes on, and what nobody else has, are left alone")
    func leftAlone() throws {
        let work = NoteDrafts.Work(file, stamp: try #require(NoteCounter.Stamp(of: file)))
        try Data("on its way".utf8).write(to: work.draft)
        let entry = try #require(drafts.begin(work))
        drafts.clear()
        #expect(FileManager.default.fileExists(atPath: work.draft.path))
        try FileManager.default.removeItem(at: work.draft)
        drafts.end(entry, of: work)
        // The old one was written in by another program after the new one was made.
        try Data("their words".utf8).write(to: work.old)
        try die(work)
        drafts.clear()
        #expect(try names() == ["Book 2.pdf", "Book.pdf"])
        #expect(try Data(contentsOf: folder.appending(path: "Book 2.pdf")) == Data("their words".utf8))
    }

    @Test("What a failed save could not take away goes later")
    func takenAwayLater() throws {
        let files = FileManager.default, place = folder.path
        #expect(throws: NoteSaver.Failure.self) {
            try NoteSaver.write(adding("ours"), pages: 1, to: file, drafts: drafts) { try? files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: place) }
        }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: place)
        #expect(try names().count == 2)
        drafts.clear()
        #expect(try names() == ["Book.pdf"])
    }
}
