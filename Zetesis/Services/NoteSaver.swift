import Foundation
import PDFKit

/// Writes the changes to a book's notes into its PDF. The file is the reader's own and may be the only copy,
/// so the new file is written beside it, read back, and only then put in its place.
enum NoteSaver {
    enum Failure: Error {
        case notRead, anotherBook, notWritten, notReadBack, keepsChanging, notReplaced(String)
    }

    /// What was written: the notes the file holds now, and its size before.
    struct Written: Sendable {
        let notes: Int
        let before: Int64
    }

    /// One file at a time: two windows may be saving the same book.
    private static let turn = NSLock()
    /// Another program may write the file while the new one is being made from it.
    private static let attempts = 3

    /// False for a file that is protected, or that stands where nothing can be written.
    static func canWrite(_ document: PDFDocument, at file: URL) -> Bool {
        let files = FileManager.default
        return !document.isEncrypted && document.allowsCommenting && files.isWritableFile(atPath: file.path)
            && files.isWritableFile(atPath: file.deletingLastPathComponent().path)
    }

    /// Does `changes` to the book at `file`, as it is on the disk now; `pages` is how many the book has.
    static func write(_ changes: [NoteChange], pages: Int, to file: URL) throws(Failure) -> Written {
        turn.lock()
        defer { turn.unlock() }
        for _ in 0..<attempts {
            if let written = try attempt(changes, pages: pages, to: file) { return written }
        }
        throw .keepsChanging
    }

    /// Nil when the file changed while the new one was being made.
    private static func attempt(_ changes: [NoteChange], pages: Int, to file: URL) throws(Failure) -> Written? {
        guard let stamp = NoteCounter.Stamp(of: file), let document = PDFDocument(url: file) else { throw .notRead }
        guard document.pageCount == pages else { throw .anotherBook }
        changes.forEach { $0.apply(to: document) }
        // Hidden, and not named as a book: an update of the index that runs meanwhile passes it by.
        let draft = file.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).zetesis-notes")
        defer { try? FileManager.default.removeItem(at: draft) }
        guard document.write(to: draft) else { throw .notWritten }
        guard let written = PDFDocument(url: draft), written.pageCount == pages else { throw .notReadBack }
        guard NoteCounter.Stamp(of: file) == stamp else { return nil }
        do {
            _ = try FileManager.default.replaceItemAt(file, withItemAt: draft)
        } catch {
            throw .notReplaced(error.localizedDescription)
        }
        return Written(notes: NoteCounter.notes(in: file) ?? 0, before: stamp.bytes)
    }
}
