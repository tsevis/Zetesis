import Foundation

/// The files that a save of notes makes beside a book, written down for as long as they are there: were the app to end
/// meanwhile, it finds them the next time, puts the book back if it is missing, and removes the rest.
struct NoteDrafts: Sendable {
    /// Where they are written down.
    let folder: URL

    /// One save. `draft` is the new file, and `old` the book as it was, until the new one is known to be in its place.
    struct Work: Codable, Sendable {
        let book: URL, draft: URL, old: URL
        let stamp: NoteCounter.Stamp

        init(_ book: URL, stamp: NoteCounter.Stamp) {
            let name = ".\(UUID().uuidString).zetesis-notes"
            (self.book, self.stamp) = (book, stamp)
            // Hidden, and not named as a book: an update of the index that runs meanwhile passes them by.
            draft = book.deletingLastPathComponent().appending(path: name)
            old = book.deletingLastPathComponent().appending(path: name + "-old")
        }
    }

    /// Held for as long as the save lasts; the system lets go of it when the app ends, however it ends.
    struct Entry { fileprivate let file: Int32, path: String }

    /// Nil when it cannot be written down: the notes are saved all the same.
    func begin(_ work: Work) -> Entry? {
        let files = FileManager.default
        guard let data = try? JSONEncoder().encode(work),
              (try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil else { return nil }
        let path = folder.appending(path: work.draft.lastPathComponent.dropFirst() + ".json").path(percentEncoded: false)
        let file = open(path, O_WRONLY | O_CREAT | O_EXCL | O_EXLOCK | O_CLOEXEC, 0o600)
        guard file >= 0 else { return nil }
        // On the disk before the files it speaks of.
        guard data.withUnsafeBytes({ write(file, $0.baseAddress, $0.count) }) == data.count, fcntl(file, F_BARRIERFSYNC) == 0 || fsync(file) == 0 else {
            unlink(path)
            close(file)
            return nil
        }
        return Entry(file: file, path: path)
    }

    /// It stays written down when something of it is still there, for the next time.
    func end(_ entry: Entry, of work: Work) {
        if !isThere(work.draft), !isThere(work.old) { unlink(entry.path) }
        close(entry.file)
    }

    private func isThere(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) }

    /// Sees to what the saves left that did not come to their end.
    func clear() {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? [] where name.hasSuffix(".json") {
            let path = folder.appending(path: name).path(percentEncoded: false)
            let file = open(path, O_RDONLY | O_EXLOCK | O_NONBLOCK | O_CLOEXEC)
            guard file >= 0 else { continue }  // somebody is saving
            defer { close(file) }
            // One that was cut short was written before there was any file beside the book.
            let work = (try? FileHandle(fileDescriptor: file, closeOnDealloc: false).readToEnd()).flatMap { try? JSONDecoder().decode(Work.self, from: $0) }
            if work.map(finish) ?? true { unlink(path) }
        }
    }

    /// False when it has to wait: the disk is away, or does not let go of a file.
    private func finish(_ work: Work) -> Bool {
        let files = FileManager.default
        guard isThere(work.book.deletingLastPathComponent()) else { return false }
        if isThere(work.old) {
            if !isThere(work.book) {
                guard (try? files.moveItem(at: work.old, to: work.book)) != nil else { return false }
            } else if NoteCounter.Stamp(of: work.old) == work.stamp {
                guard (try? files.removeItem(at: work.old)) != nil else { return false }
            } else {
                // Another program wrote in it at the last moment, and what it wrote is nowhere else: it stands beside the book.
                guard (try? files.moveItem(at: work.old, to: free(beside: work.book))) != nil else { return false }
            }
        }
        return !isThere(work.draft) || (try? files.removeItem(at: work.draft)) != nil
    }

    /// "Book 2.pdf", or the first number that is not taken.
    private func free(beside book: URL) -> URL {
        let folder = book.deletingLastPathComponent(), stem = book.deletingPathExtension().lastPathComponent
        return (2...).lazy.map { folder.appending(path: "\(stem) \($0).\(book.pathExtension)") }.first { !isThere($0) } ?? book
    }
}
