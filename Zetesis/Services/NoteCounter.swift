import CoreGraphics
import Foundation

/// Counts the notes a PDF carries, whoever made them, without drawing a page.
enum NoteCounter {
    /// A file as it stood when it was looked at.
    struct Stamp: Codable, Sendable, Equatable {
        let bytes: Int64
        let modified: Date

        init?(of file: URL) {
            var file = file
            file.removeAllCachedResourceValues()
            guard let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                  let bytes = values.fileSize, let modified = values.contentModificationDate else { return nil }
            self.bytes = Int64(bytes)
            self.modified = modified
        }
    }

    /// Nil when the file cannot be read, as one that is locked or is not a PDF.
    static func notes(in file: URL) -> Int? {
        guard let document = CGPDFDocument(file as CFURL), document.isUnlocked, document.numberOfPages > 0 else { return nil }
        return (1...document.numberOfPages).reduce(0) { $0 + notes(on: document.page(at: $1)) }
    }

    private static func notes(on page: CGPDFPage?) -> Int {
        var marks: CGPDFArrayRef?
        guard let dictionary = page?.dictionary, CGPDFDictionaryGetArray(dictionary, "Annots", &marks), let marks else { return 0 }
        return (0..<CGPDFArrayGetCount(marks)).count { index in
            var mark: CGPDFDictionaryRef?
            var subtype: UnsafePointer<CChar>?
            guard CGPDFArrayGetDictionary(marks, index, &mark), let mark,
                  CGPDFDictionaryGetName(mark, "Subtype", &subtype), let subtype else { return false }
            return NoteKind.isNote(String(cString: subtype))
        }
    }
}
