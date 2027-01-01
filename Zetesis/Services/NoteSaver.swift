import Foundation
import PDFKit

/// Writes the changes to a book's notes into its PDF. The file is the reader's own and may be the only copy,
/// so the new file is written beside it, read back, and only then put in its place. The old one goes last.
enum NoteSaver {
    enum Failure: Error {
        case notRead, anotherBook, notWritten, notReadBack, keepsChanging, notReplaced(String)
    }

    /// What was written: the notes the file holds now, and its size before.
    struct Written: Sendable {
        let notes: Int
        let before: Int64
        /// The note each of the changes left in the file; nil for one that left none.
        let left: [NoteRecord?]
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

    /// Does `changes` to the book at `file`, as it is on the disk now; `pages` is how many the book has. What is made
    /// beside it is written down in `drafts`. `meanwhile` is for the tests: what another program does at the last moment.
    static func write(_ changes: [NoteChange], pages: Int, to file: URL, drafts: NoteDrafts? = nil,
                      meanwhile: () -> Void = {}) throws(Failure) -> Written {
        turn.lock()
        defer { turn.unlock() }
        for _ in 0..<attempts {
            if let written = try attempt(changes, pages: pages, to: file, drafts, meanwhile) { return written }
        }
        throw .keepsChanging
    }

    /// Nil when the file changed while the new one was being made.
    private static func attempt(_ changes: [NoteChange], pages: Int, to file: URL, _ drafts: NoteDrafts?,
                                _ meanwhile: () -> Void) throws(Failure) -> Written? {
        guard let stamp = NoteCounter.Stamp(of: file), let document = PDFDocument(url: file) else { throw .notRead }
        guard document.pageCount == pages else { throw .anotherBook }
        let left = changes.map { $0.apply(to: document) }
        let work = NoteDrafts.Work(file, stamp: stamp), draft = work.draft, entry = drafts?.begin(work)
        defer {
            try? FileManager.default.removeItem(at: draft)
            if let entry { drafts?.end(entry, of: work) }
        }
        guard document.write(to: draft), isOnDisk(draft) else { throw .notWritten }
        guard let written = PDFDocument(url: draft), written.pageCount == pages else { throw .notReadBack }
        guard NoteCounter.Stamp(of: file) == stamp else { return nil }
        meanwhile()
        guard try replace(work) else { return nil }
        return Written(notes: NoteCounter.notes(in: file) ?? 0, before: stamp.bytes, left: left.map { $0.map(NoteRecord.init) })
    }
}

private extension NoteSaver {
    /// Not in the memory of the disk only: were the power cut after the old file is gone, the new one could be empty.
    static func isOnDisk(_ draft: URL) -> Bool {
        let file = open(draft.path(percentEncoded: false), O_RDONLY | O_CLOEXEC)
        guard file >= 0 else { return false }
        defer { close(file) }
        return fcntl(file, F_FULLFSYNC) == 0 || fsync(file) == 0
    }

    /// Puts the new file in the book's place, and removes the old one once it is seen to be the one the notes were put in.
    /// False when another program wrote in it at the last moment: then that one is in its place again.
    static func replace(_ work: NoteDrafts.Work) throws(Failure) -> Bool {
        let files = FileManager.default
        do {
            _ = try files.replaceItemAt(work.book, withItemAt: work.draft, backupItemName: work.old.lastPathComponent, options: .withoutDeletingBackupItem)
        } catch {
            // Halfway, the book may be under its other name only.
            if !files.fileExists(atPath: work.book.path) { try? files.moveItem(at: work.old, to: work.book) }
            throw .notReplaced(error.localizedDescription)
        }
        // A disk may keep no old one: then there is nothing to compare.
        guard files.fileExists(atPath: work.old.path) else { return true }
        let isSame = NoteCounter.Stamp(of: work.old) == work.stamp
        do {
            if isSame { try files.removeItem(at: work.old) } else { _ = try files.replaceItemAt(work.book, withItemAt: work.old) }
        } catch {
            if !isSame { throw .notReplaced(error.localizedDescription) }
        }
        return isSame
    }
}

/// One save of a book's notes. It is done once, by whoever asks first for its result; another who asks meanwhile
/// waits for it. Quitting asks at once for that of a save in progress.
final class NoteSave: @unchecked Sendable {
    private let lock = NSLock()
    private let work: @Sendable () -> Result<NoteSaver.Written, NoteSaver.Failure>
    private var done: Result<NoteSaver.Written, NoteSaver.Failure>?

    init(_ changes: [NoteChange], pages: Int, to file: URL, drafts: NoteDrafts? = nil) {
        work = {
            do throws(NoteSaver.Failure) { return .success(try NoteSaver.write(changes, pages: pages, to: file, drafts: drafts)) } catch { return .failure(error) }
        }
    }

    func result() -> Result<NoteSaver.Written, NoteSaver.Failure> {
        lock.withLock {
            if let done { return done }
            let made = work()
            done = made
            return made
        }
    }
}
