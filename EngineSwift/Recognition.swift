import Foundation

/// Whether a book's pages are pictures whose text is to be recognised (needs_ocr and ocr_plan of Engine/extract.py).
enum Recognition {
    case none, done
    /// share: the part of the pages that have text, so that books that are scans through and through are recognised
    /// before picture books with a few captions to find.
    case pending(files: [String], share: Double)

    /// A page with less text than this is a picture.
    static let minText = 20
    private static let minMissing = 3.0, missingShare = 0.1

    struct Scan {
        let name: String, pages: Int, withText: Int

        init(name: String, pages: Int, withText: Int) { (self.name, self.pages, self.withText) = (name, pages, withText) }

        init(name: String, text: String) {
            self.name = name
            pages = text.utf8.reduce(0) { $0 + ($1 == String.pageEnd ? 1 : 0) }
            withText = text.pages.count { $0.stripped.codePoints >= minText }
        }

        /// More than a few pages, and a tenth of the book, have no text.
        var isWanted: Bool { Double(pages - withText) >= max(minMissing, Double(pages) * missingShare) }
    }

    static func wanted(_ scans: [Scan]) -> Recognition {
        let wanted = scans.filter(\.isWanted)
        if wanted.isEmpty { return .none }
        let share = Double(wanted.map(\.withText).reduce(0, +)) / Double(max(wanted.map(\.pages).reduce(0, +), 1))
        return .pending(files: wanted.map(\.name), share: Double(String(format: "%.3f", share)) ?? share)
    }

    var note: JSONObject {
        switch self {
        case .none: JSONObject([("state", .string("none"))])
        case .done: JSONObject([("state", .string("done"))])
        case .pending(let files, let share): JSONObject([("state", .string("pending")), ("files", .strings(files)), ("share", .double(share))])
        }
    }

    /// rows with the PDF pages that are empty in them taken from old, where recognition filled them.
    static func keep(_ old: [JSONValue], in rows: [JSONValue]) -> [JSONValue] {
        func hasText(_ row: JSONValue) -> Bool { (row.object?["text"]?.string ?? "").stripped.codePoints >= minText }
        func pdfPage(_ row: JSONValue) -> Int64? { row.object?["src"]?.string == "pdf" ? row.object?["page"]?.integer : nil }
        let recognised = Dictionary(old.compactMap { row in hasText(row) ? pdfPage(row).map { ($0, row) } : nil }) { $1 }
        return rows.map { row in hasText(row) ? row : pdfPage(row).flatMap { recognised[$0] } ?? row }
    }
}
