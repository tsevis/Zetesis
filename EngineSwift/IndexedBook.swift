import Foundation

/// A book as the index's table of books has it.
struct IndexedBook {
    struct NotUnderstood: LocalizedError {
        var errorDescription: String? { "the inventory is not in the form expected" }
    }

    /// A title found in this many books or more is the stamp of whoever made the files, not a title.
    private static let sharedBy = 3

    let key: ExactText, title: String, author: String, files: [String]
    /// The values of IndexSchema.bookFields.
    let fields: [DatabaseValue]

    /// The books of the inventory, with the topics they are in and the titles they give themselves.
    static func all(home: EngineHome) throws -> [IndexedBook] {
        func object(_ path: PosixPath) throws -> JSONObject {
            if try path.isMissing() { return JSONObject() }
            guard let object = try JSONReader.read(path.contents()).object else { throw NotUnderstood() }
            return object
        }
        let found = try object(home.metadata), topics = try object(home.topics)
        guard let books = try JSONReader.read(home.inventory.contents()).array else { throw NotUnderstood() }
        let titles = Dictionary(grouping: found.keys.compactMap { found[$0]?.object?["title"]?.string }) { ExactText($0) }
        let shared = Set(titles.filter { $0.value.count >= sharedBy }.keys)
        return try books.map { try IndexedBook($0, topics: topics, found: found, shared: shared) }
    }

    private init(_ json: JSONValue, topics: JSONObject, found: JSONObject, shared: Set<ExactText>) throws {
        guard let book = json.object, let key = book["key"]?.string, let title = book["title"]?.string, let author = book["author"]?.string,
              let files = book["files"]?.strings, let markdown = book["md"]?.strings, let images = book["images"]?.integer else { throw NotUnderstood() }
        let topic = topics[ExactText(key)]?.object ?? JSONObject()
        let named = author.isEmpty ? Self.embedded(found[ExactText(key)]?.object, inPlaceOf: title, shared: shared) : nil
        func list(_ strings: [String]) -> DatabaseValue { .string(String(decoding: JSONWriter.write(.strings(strings)), as: UTF8.self)) }
        self.key = ExactText(key)
        self.files = files + markdown
        (self.title, self.author) = (named?.title ?? title, named?.author ?? author)
        fields = [.string(self.title), .string(self.author), .string(topic["topic"]?.string ?? ""),
                  .string((topic["tags"]?.strings ?? []).joined(separator: ", ")), .integer(topic["auto"]?.bool ?? topic.keys.isEmpty ? 1 : 0),
                  list(files), list(markdown), .string(book["folder"]?.string), list(book["extra_folders"]?.strings ?? []), .integer(images)]
    }

    /// The title a book gives itself wins only when it comes with an author or the file's name is an id: a plain file
    /// name is usually better than a stray title left in the file.
    private static func embedded(_ found: JSONObject?, inPlaceOf name: String, shared: Set<ExactText>) -> (title: String, author: String)? {
        guard let title = found?["title"]?.string, EmbeddedTitle.isReal(title), !shared.contains(ExactText(title)), !isID(title) else { return nil }
        let author = found?["author"]?.string ?? ""
        // Titles copied from web pages keep their escapes ("&amp;").
        return author.isEmpty && !isID(name) ? nil : (Markup.unescaped(title), Markup.unescaped(author))
    }

    /// Names that say nothing about the book: numbers, catalogue ids, scanner output.
    private static func isID(_ name: String) -> Bool {
        let scalars = name.unicodeScalars
        return !scalars.contains(where: \.isWordLetter)
            || (scalars.contains(where: \.isDecimal) && scalars.allSatisfy { $0.isWord || $0 == "." || $0 == "-" })
    }

    /// Its pages as the index holds them; none before its text was read.
    func pages(_ cache: TextCache) throws -> [IndexedPage] {
        if try cache.text.isMissing() { return [] }
        let pages = IndexedPage.withoutCopies(try cache.readRows().map(IndexedPage.init))
        if pages.count > IndexSchema.maxPages { complain("\(key.string): \(pages.count) pages, keeping the first \(IndexSchema.maxPages)") }
        return Array(pages.prefix(IndexSchema.maxPages))
    }

    /// When the book's files arrived on this disk.
    func firstSeen(_ places: LibraryPlaces) -> Double {
        files.compactMap { places.place($0).changed }.min() ?? Date().timeIntervalSince1970
    }
}
