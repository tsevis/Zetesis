import Foundation

/// A book or a paper as a catalogue on the internet tells of it, or as the library's own books cite it.
struct FoundWork: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable { case book, paper }

    /// Who told of it.
    enum Source: String, Codable, Sendable { case openLibrary, openAlex, library }

    let id: String
    let kind: Kind
    let title: String, author: String, year: String
    var isbn = "", doi = "", arxiv = ""
    let source: Source
    /// Anyone may read it on the internet.
    var isFree = false

    /// A title of fewer words is many works' title.
    private static let leastWords = 3

    /// As the shops know a book.
    var asBook: WindowBook { WindowBook(id: id, title: title, author: author, year: year) }

    var byline: String { asBook.byline }

    /// The same work as another, whoever tells of it. Books may differ in the subtitle; papers may not, where a longer
    /// title is another paper's.
    func isSame(as other: FoundWork) -> Bool { Known(self).isSame(as: Known(other)) }

    /// The same title by the same author, or the same number: a book of a longer title is another wish.
    func isExactly(_ other: FoundWork) -> Bool { Known(self).isExactly(Known(other)) }

    /// Its page in the catalogue that told of it, or where its number leads.
    var page: URL? {
        if !arxiv.isEmpty { return ArXiv.page(arxiv) }
        if !doi.isEmpty { return doi.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "https://doi.org/\($0)") } }
        switch source {
        // The number is the service's word: it must not choose another host.
        case .openLibrary: return id.hasPrefix("/works/") ? URL(string: "https://\(OpenLibrary.host)\(id)") : nil
        case .openAlex where id.hasPrefix("W"): return URL(string: "https://openalex.org/\(id)")
        case .openAlex, .library: return nil
        }
    }

    /// What it is told by, worked out once for many comparisons.
    struct Known: Sendable {
        private let id: String, book: WindowBook.Work, title: String, mainTitle: String, surname: String, authors: String, doi: String
        private let isPaper: Bool, isLong: Bool

        init(_ work: FoundWork) {
            let asBook = work.asBook
            (book, title, doi, isPaper) = (asBook.work, WindowBook.plain(work.title), work.doi, work.kind == .paper)
            (surname, authors) = (WindowBook.plain(asBook.surname), WindowBook.plain(work.author))
            (id, mainTitle) = (work.id, WindowBook.plain(asBook.mainTitle))
            isLong = work.title.split(whereSeparator: \.isWhitespace).count >= FoundWork.leastWords
        }

        func isSame(as other: Known) -> Bool {
            if !doi.isEmpty, doi == other.doi { return true }
            // Without an author only a whole title that is not many works' tells one.
            guard !surname.isEmpty, !other.surname.isEmpty else { return isLong && title == other.title }
            return isPaper || other.isPaper ? isExactly(other) : book.isSame(as: other.book)
        }

        func isExactly(_ other: Known) -> Bool {
            if id == other.id || !doi.isEmpty && doi == other.doi { return true }
            guard !surname.isEmpty, !other.surname.isEmpty else { return isLong && title == other.title }
            let isOneTitle = isPaper || other.isPaper ? title == other.title : mainTitle == other.mainTitle
            return isOneTitle && !title.isEmpty && (other.authors.contains(surname) || authors.contains(other.surname))
        }
    }
}

extension FoundWork {
    /// A book of the shop window or of those the library cites.
    init(_ book: WindowBook) {
        self.init(id: book.id, kind: .book, title: book.title, author: book.author, year: book.year,
                  source: book.id.hasPrefix("/works/") ? .openLibrary : .library, isFree: book.scan != nil)
    }

    init(_ shoot: Shoot) {
        self.init(id: shoot.id, kind: .paper, title: shoot.title, author: shoot.authors.joined(separator: "; "), year: shoot.year.map(String.init) ?? "",
                  doi: shoot.doi, arxiv: shoot.arxiv, source: .openAlex, isFree: !shoot.arxiv.isEmpty)
    }

    /// What the library's papers cite may be a paper or a book: nobody told which.
    init(_ missing: PaperCatalog.MissingWork) {
        self.init(id: missing.id, kind: .paper, title: missing.title, author: missing.author, year: missing.year, source: .library)
    }

    init(_ work: OpenAlex.Work) {
        self.init(id: work.id, kind: work.isBook ? .book : .paper, title: work.title, author: work.authors.joined(separator: "; "),
                  year: work.year.map(String.init) ?? "", doi: work.doi, arxiv: work.arxiv, source: .openAlex, isFree: work.isFree || !work.arxiv.isEmpty)
    }
}
