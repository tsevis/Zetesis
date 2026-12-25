import Foundation
import PDFKit

/// Writes a book's notes into its PDF. The file is the reader's own and may be the only copy, so the
/// new file is written beside it, read back, and only then put in its place.
enum NoteSaver {
    enum Failure: Error {
        case notWritten, notReadBack, notReplaced(String)
    }

    /// False for a file that is protected, or that stands where nothing can be written.
    static func canWrite(_ document: PDFDocument, at file: URL) -> Bool {
        let files = FileManager.default
        return !document.isEncrypted && document.allowsCommenting && files.isWritableFile(atPath: file.path)
            && files.isWritableFile(atPath: file.deletingLastPathComponent().path)
    }

    static func write(_ document: PDFDocument, to file: URL) throws(Failure) {
        // Hidden, and not named as a book: an update of the index that runs meanwhile passes it by.
        let draft = file.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).zetesis-notes")
        defer { try? FileManager.default.removeItem(at: draft) }
        guard document.write(to: draft) else { throw .notWritten }
        guard let written = PDFDocument(url: draft), written.pageCount == document.pageCount else { throw .notReadBack }
        do {
            _ = try FileManager.default.replaceItemAt(file, withItemAt: draft)
        } catch {
            throw .notReplaced(error.localizedDescription)
        }
    }
}
