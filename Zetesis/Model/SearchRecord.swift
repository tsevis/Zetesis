import Foundation

/// What a search found, ready to be written as a file for people or for programs.
struct SearchRecord: Codable, Equatable, Sendable {
    struct Passage: Codable, Equatable, Sendable {
        /// "page" of the PDF, or "part" in books without pages.
        let kind: String
        let place: Int
        let text: String
        /// The words of the text that the search asked for.
        let matches: [String]
    }

    struct Found: Codable, Equatable, Sendable {
        let title: String, author: String?, topic: String?
        let tags: [String]
        /// "words", "meaning", or "title" when only the title, author or topic matches.
        let by: String
        /// Matching pages, or the nearest ones in a book found by meaning.
        let pages: Int
        let passages: [Passage]
        let files: [String]?
    }

    var format = "zetesis.search"
    var version = 1
    let search: String, scope: String?
    let date: Date
    let books: [Found]
}

extension SearchRecord {
    /// Files are named only when `library` is given: a file to be given away should not say where the books are.
    static func build(outcome: SearchOutcome, hits: [BookHit], titleMatches: [Book], scope: String?, library: URL?, date: Date = .now,
                      pages: @MainActor (Int64) async throws -> [PageHit]) async throws -> SearchRecord {
        var books: [Found] = []
        for hit in hits {
            try Task.checkCancellation()
            let passages = try await pages(hit.book.id).map(Passage.init)
            books.append(Found(hit.book, by: hit.matchesWords ? "words" : "meaning", pages: hit.pages, passages: passages, library: library))
        }
        let inside = Set(hits.map(\.id))
        books += titleMatches.filter { !inside.contains($0.id) }.map { Found($0, by: "title", pages: 0, passages: [], library: library) }
        return SearchRecord(search: outcome.text, scope: scope, date: date, books: books)
    }

    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    var day: String { date.formatted(date: .long, time: .omitted) }

    var summary: String {
        [String(localized: "Books: \(books.count)"), scope, day].compactMap(\.self).joined(separator: " · ")
    }
}

extension SearchRecord.Passage {
    init(_ page: PageHit) {
        let words = page.snippet.parts.filter(\.isMatch).map(\.text)
        self.init(kind: page.isPDFPage ? "page" : "part", place: page.page,
                  text: page.snippet.plain.split(whereSeparator: \.isWhitespace).joined(separator: " "),
                  matches: words.reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
    }

    var label: String { kind == "page" ? String(localized: "p. \(place)") : "§\(place)" }

    /// The text cut at the words that match.
    var parts: [(text: String, isMatch: Bool)] {
        var parts: [(String, Bool)] = [], at = text.startIndex
        while let next = matches.compactMap({ text.range(of: $0, range: at..<text.endIndex) }).min(by: { ($0.lowerBound, $1.upperBound) < ($1.lowerBound, $0.upperBound) }),
              !next.isEmpty {
            if at < next.lowerBound { parts.append((String(text[at..<next.lowerBound]), false)) }
            parts.append((String(text[next]), true))
            at = next.upperBound
        }
        if at < text.endIndex { parts.append((String(text[at...]), false)) }
        return parts
    }
}

extension SearchRecord.Found {
    init(_ book: Book, by: String, pages: Int, passages: [SearchRecord.Passage], library: URL?) {
        self.init(title: book.title, author: book.author.isEmpty ? nil : book.author, topic: Topic.isUnsorted(book.topic) ? nil : book.topic,
                  tags: book.tags, by: by, pages: pages, passages: passages,
                  files: library.map { library in book.files.map { library.appending(path: $0).path(percentEncoded: false) } })
    }

    /// The author, the topic and how much was found.
    var line: String {
        let count: String? = switch by {
        case "words": String(localized: "Pages with matches: \(pages)")
        case "meaning": String(localized: "Nearest pages by meaning: \(pages)")
        default: nil
        }
        return [author, topic, count].compactMap(\.self).joined(separator: " · ")
    }
}
