import CoreGraphics
import Foundation

/// Which of a PDF's annotations are a reader's notes, and how a mark over lines of text is written.
enum NoteKind {
    /// False for what a publisher puts in a file: links, form fields, and the windows that notes open in.
    static func isNote(_ subtype: String) -> Bool { made.contains(subtype) }

    /// The subtypes a person makes while reading, in Acrobat, in Preview or here.
    private static let made: Set<String> = [
        "Text", "FreeText", "Highlight", "Underline", "Squiggly", "StrikeOut", "Ink", "Caret",
        "Square", "Circle", "Line", "Polygon", "PolyLine", "Stamp", "FileAttachment",
    ]

    /// The box that holds every line of a mark.
    static func bounds(of lines: [CGRect]) -> CGRect {
        lines.dropFirst().reduce(lines.first ?? .zero) { $0.union($1) }
    }

    /// The corners of each line, measured from the box's own corner, in the order a PDF wants them:
    /// top left, top right, bottom left, bottom right. A mark without them is not drawn by other readers.
    static func corners(of lines: [CGRect], in bounds: CGRect) -> [CGPoint] {
        lines.flatMap { line in
            let box = line.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            return [CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY),
                    CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY)]
        }
    }
}

/// How many notes each book was found to carry, and the file that was counted: a file that has changed
/// since is counted again.
struct NoteTally: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        let bytes: Int64
        let modified: Double
        let notes: Int
    }

    private(set) var entries: [String: Entry] = [:]

    /// Nil when the book was never counted, or its file is not the one that was.
    func notes(of key: String, bytes: Int64, modified: Date) -> Int? {
        guard let entry = entries[key], entry.bytes == bytes, entry.modified == modified.timeIntervalSince1970 else { return nil }
        return entry.notes
    }

    func with(_ key: String, bytes: Int64, modified: Date, notes: Int) -> NoteTally {
        var next = self
        next.entries[key] = Entry(bytes: bytes, modified: modified.timeIntervalSince1970, notes: notes)
        return next
    }
}
