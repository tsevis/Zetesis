import Foundation

/// One book of the library, as the index knows it.
struct Book: Identifiable, Hashable, Sendable {
    let id: Int64
    let key: String
    let title: String
    let author: String
    let topic: String
    let tags: [String]
    /// The topic was guessed by the engine from similar books, not checked by a person.
    let autoTopic: Bool
    /// Book files (PDF, EPUB, …) relative to the library folder.
    let files: [String]
    let markdown: [String]
    /// The folder with the md version and its images, relative to the library folder.
    let folder: String?
    let images: Int
    let pages: Int
    let added: Date

    /// A person said what it is about: by choosing its topic, or by putting it in a folder of that name.
    /// The engine's rule (Engine/witnesses.py, is_placed).
    var isPlaced: Bool {
        guard !Topic.isUnsorted(topic) else { return false }
        return !autoTopic || key.split(separator: "/").dropLast().contains {
            $0.compare(topic, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
    }

    var mainPDF: String? { files.first { $0.lowercased().hasSuffix(".pdf") } }

    /// The same book filed under another topic, by hand unless `auto`.
    func with(topic: String, auto: Bool = false) -> Book {
        Book(id: id, key: key, title: title, author: author, topic: topic, tags: tags, autoTopic: auto,
             files: files, markdown: markdown, folder: folder, images: images, pages: pages, added: added)
    }
    var mainFile: String? { mainPDF ?? files.first }
    /// The kinds of file it has, as "pdf" and "md".
    var formats: Set<String> { Set((files + markdown).map { ($0 as NSString).pathExtension.lowercased() }) }
}

/// A book with matching pages for the current search.
struct BookHit: Identifiable, Hashable, Sendable {
    let book: Book
    /// Pages that contain the words; for a book found only by meaning, its pages near the query.
    let pages: Int
    let score: Double
    /// The book has pages with the search's words (not only pages near it in meaning).
    let matchesWords: Bool
    var id: Int64 { book.id }
}

/// One matching page, with the passage around the match.
struct PageHit: Identifiable, Hashable, Sendable {
    /// The page's rowid in the index.
    let id: Int64
    let page: Int
    /// Where the text came from: "pdf", "md", "epub" or "txt".
    let source: String
    let images: [String]
    let snippet: Snippet

    /// PDF and md page numbers are pages of the PDF; EPUB and text numbers are chapters or chunks.
    var isPDFPage: Bool { source == "pdf" || source == "md" }
}

/// Topic names come from the library; the engine's empty name means "not sorted yet".
enum Topic {
    static let unsorted = ""
    /// What earlier versions of the engine called unsorted books (Engine/config.py, LEGACY_UNSORTED).
    static let legacyUnsorted = "Άλλα"

    static func isUnsorted(_ name: String) -> Bool { name == unsorted || name == legacyUnsorted }

    /// The name a library uses for unsorted books: the old one where it is still in use.
    static func unsortedName(in names: [String]) -> String {
        names.contains(legacyUnsorted) ? legacyUnsorted : unsorted
    }

    static func displayName(_ name: String) -> String {
        name.isEmpty ? String(localized: "Unsorted") : name
    }
}

struct SearchOutcome: Sendable {
    let text: String
    let query: String
    /// Books whose title, author, topic or tags match.
    let titleMatches: [Book]
    /// Books with matching pages, best first.
    let hits: [BookHit]
    let elapsed: TimeInterval
    /// A search by meaning: each book's nearest pages, best first. nil for a search by words.
    let meaningPages: [Int64: [Int64]]?

    var totalPages: Int { hits.reduce(0) { $0 + $1.pages } }
    /// Pages with the words, which decides how their passages are fetched (SearchEngine.rankedPassageLimit).
    var wordPages: Int { hits.reduce(0) { $0 + ($1.matchesWords ? $1.pages : 0) } }
    static let empty = SearchOutcome(text: "", query: "", titleMatches: [], hits: [], elapsed: 0, meaningPages: nil)
}
