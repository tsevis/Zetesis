/// A row of a book's text cache, kept as it was read but for what is asked of it.
struct CachedPage {
    struct NotUnderstood: Error {}

    let json: JSONValue, source: String, number: Int64, text: String

    init(_ json: JSONValue) throws {
        guard let row = json.object, let source = row["src"]?.string, let text = row["text"]?.string, case .integer(let digits) = row["page"] else {
            throw NotUnderstood()
        }
        (self.json, self.source, self.text) = (json, source, text)
        // Caches made when a page's number was taken as the file gave it may hold any number.
        number = Int64(digits) ?? .max
    }

    static func all(_ cache: TextCache) throws -> [CachedPage] { try cache.readRows().map(CachedPage.init) }

    /// The rows with the pages that were recognised in place of the PDF's own.
    static func merged(_ rows: [CachedPage], _ found: [Int64: String]) -> [JSONValue] {
        let found = found.filter { $0.value.codePoints >= BookReader.minPage }
        let kept = rows.filter { !($0.source == "pdf" && found[$0.number] != nil) }.map { (page: $0.number, source: $0.source, json: $0.json) }
        let added = found.map { page, text in
            // Tesseract writes the micro sign for the Greek μ.
            (page: page, source: "pdf", json: PageText(source: "pdf", page: Int(page), text: text.replacing("\u{B5}", with: "\u{3BC}")).json)
        }
        return (kept + added).enumerated().sorted { a, b in
            (a.element.page, ExactText(a.element.source), a.offset) < (b.element.page, ExactText(b.element.source), b.offset)
        }.map(\.element.json)
    }
}
