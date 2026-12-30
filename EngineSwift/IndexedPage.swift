/// A page as the index keeps it, from the rows of the text cache.
struct IndexedPage {
    struct NotUnderstood: Error {}

    /// Letters on a PDF page before its copy in Markdown is dropped.
    private static let enough = 200

    let source: String, page: Int64, text: String
    var images: [String]

    init(_ json: JSONValue) throws {
        guard let row = json.object, let source = row["src"]?.string, let text = row["text"]?.string, case .integer(let digits) = row["page"] else {
            throw NotUnderstood()
        }
        // Caches made when a page's number was taken as the file gave it may hold one past what SQLite does.
        (self.source, page, self.text, images) = (source, Int64(digits) ?? .max, text, row["images"]?.strings ?? [])
    }

    /// One copy of each page's text, the PDF's where it can be, whose page numbers are the real ones (dedupe in
    /// Engine/build_index.py). A page's Markdown is dropped only when the PDF's page holds at least half as much: a PDF
    /// with only a text cover must not hide it. Chapters are dropped when the PDF has at least half their text.
    static func withoutCopies(_ rows: [IndexedPage]) -> [IndexedPage] {
        let lengths = rows.map(\.text.codePoints)
        func total(_ source: String) -> Int { zip(rows, lengths).reduce(0) { $0 + ($1.0.source == source ? $1.1 : 0) } }
        // A DjVu copy counts as the PDF when it holds more text: a scan may have text only on its cover.
        let paged = total("djvu") > total("pdf") ? "djvu" : "pdf", other = paged == "pdf" ? "djvu" : "pdf"
        var printed: [Int64: Int] = [:], markdown: [Int64: Int] = [:], chapters = 0
        for (row, length) in zip(rows, lengths) {
            switch row.source {
            case paged: printed[row.page] = length
            case "md": markdown[row.page, default: 0] += length
            case "epub", "txt": chapters += length
            default: break
            }
        }
        let covered = Set(markdown.filter { Double(printed[$0.key] ?? 0) >= max(Double(enough), Double($0.value) / 2) }.keys)
        let dropsChapters = chapters > 0 && Double(printed.values.reduce(0, +)) >= Double(chapters) / 2
        // Of two files with the same page, the last one's.
        var pages: [Int64: IndexedPage] = Dictionary(rows.filter { $0.source == paged }.map { ($0.page, $0) }) { $1 }
        var kept: [IndexedPage] = []
        for row in rows where row.source != paged && row.source != other {
            if row.source == "md", covered.contains(row.page) {
                pages[row.page]?.images += row.images
            } else if !(dropsChapters && ["epub", "txt"].contains(row.source)) {
                kept.append(row)
            }
        }
        return (kept + pages.values).enumerated().sorted { a, b in
            (a.element.page, a.element.source, a.offset) < (b.element.page, b.element.source, b.offset)
        }.map(\.element)
    }
}
