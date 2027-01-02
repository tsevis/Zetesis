import Foundation

/// Open Library: which books exist about something, and their covers. Only the words asked about are sent.
enum OpenLibrary {
    private struct Answer: Decodable { let docs: [Readable<Work>] }

    private struct Work: Decodable {
        let key: String
        let title: String
        let authors: [String]?
        let year: Int?
        let courses: Int?
        let subjects: [String]?
        let numbers: [String]?
        let isbns: [String]?
        let cover: Int?
        let access: String?

        enum CodingKeys: String, CodingKey {
            case key, title, authors = "author_name", year = "first_publish_year", courses = "osp_count", subjects = "subject", numbers = "ddc", isbns = "isbn", cover = "cover_i", access = "ebook_access"
        }
    }

    /// The two questions about a topic: what universities teach, and what has been printed again and again.
    enum Order: String, CaseIterable, Sendable {
        case taught = "osp_count desc", printed = "editions"
    }

    static let host = "openlibrary.org"
    /// The service asks those who do not say who they are for one question a second.
    static let pause: Duration = .seconds(1)
    private static let bookFields = "key,title,author_name,first_publish_year,osp_count,subject,ddc,isbn,cover_i"
    private static let limit = 400, coreLimit = 250, numbersLimit = 200, mostFound = 50
    /// A book that fewer courses have on their list is left to the other question.
    private static let leastCourses = 5
    /// Stories are not what a topic of a working library asks for.
    private static let stories = ["fiction", "juvenile", "novel", "poetry", "drama"]

    /// Books filed under a heading that is one of the words, or that have them both in the title and in a heading.
    /// The words anywhere would bring the photographic edition of Dracula.
    static func search(about words: [String], by order: Order) -> URL? {
        guard !words.isEmpty else { return nil }
        let any = words.flatMap(TopicWords.forms).map { "\"\($0.quoted)\"" }.joined(separator: " OR ")
        let query = "(subject_key:(\(any)) OR (title:(\(any)) AND subject:(\(any))))"
            + (order == .taught ? " AND osp_count:[\(leastCourses) TO *]" : "")
        return address([("q", query), ("sort", order.rawValue), ("limit", "\(limit)"),
                        ("fields", bookFields)])
    }

    /// The books that courses assign most among those filed under one heading, by its name or its number: the core list of
    /// a field.
    static func core(of heading: String) -> URL? {
        let keys = TopicWords.forms(of: heading).map { "\"\($0.replacing(" ", with: "_").quoted)\"" }.joined(separator: " OR ")
        let numbers = SubjectHeadings.dewey[heading, default: []].map { "\($0)*" }.joined(separator: " OR ")
        let filed = numbers.isEmpty ? "subject_key:(\(keys))" : "(subject_key:(\(keys)) OR ddc:(\(numbers)))"
        return address([("q", "\(filed) AND osp_count:[\(WindowJudge.coreCourses) TO *]"), ("sort", Order.taught.rawValue),
                        ("limit", "\(coreLimit)"), ("fields", bookFields)])
    }

    /// The books that a question of the person's is about, the nearest first.
    static func find(_ words: String, in field: WorkQuestion.Field) -> URL? {
        let name = switch field {
        case .topic: "q"
        case .title: "title"
        case .author: "author"
        }
        return address([(name, words), ("limit", "\(mostFound)"), ("fields", "key,title,author_name,first_publish_year,isbn,ebook_access")])
    }

    static func search(for book: WindowBook) -> URL? {
        address([("title", book.mainTitle), ("author", book.surname), ("limit", "3"), ("fields", "key,title,cover_i")])
    }

    /// What librarians filed the books of a question under; the question is the engine's (EngineSwift/Catalogue.swift).
    static func numbers(_ query: String) -> URL? {
        address([("q", query), ("limit", "\(numbersLimit)"), ("fields", "title,author_name,isbn,ddc,lcc")])
    }

    static func cover(_ number: Int) -> URL? { URL(string: "https://covers.openlibrary.org/b/id/\(number)-L.jpg") }

    private static func address(_ fields: [(String, String)]) -> URL? {
        var address = URLComponents(string: "https://\(host)/search.json")
        address?.queryItems = fields.map { URLQueryItem(name: $0.0, value: $0.1) }
        return address?.url
    }

    /// The books of an answer that have an author and are no stories.
    static func books(in answer: Data) throws -> [Candidate] {
        try JSONDecoder().decode(Answer.self, from: answer).docs.compactMap(\.value).compactMap { work in
            let subjects = work.subjects ?? []
            guard let author = work.authors?.first, !stories.contains(where: subjects.joined(separator: " ").localizedCaseInsensitiveContains) else { return nil }
            let book = WindowBook(id: work.key, title: work.title, author: author, year: work.year.map(String.init) ?? "",
                                  courses: work.courses ?? 0, cover: work.cover)
            return Candidate(book: book, subjects: subjects, numbers: work.numbers ?? [], isbns: work.isbns ?? [])
        }
    }

    /// The books of an answer to the person's own question, whatever they are.
    static func works(in answer: Data) throws -> [FoundWork] {
        try JSONDecoder().decode(Answer.self, from: answer).docs.compactMap(\.value).map { work in
            FoundWork(id: work.key, kind: .book, title: work.title, author: (work.authors ?? []).joined(separator: "; "), year: work.year.map(String.init) ?? "",
                      isbn: work.isbns?.first { $0.count == 13 } ?? work.isbns?.first ?? "", source: .openLibrary, isFree: work.access == "public")
        }
    }

    /// The cover of the book that was asked for, not of another the search gave instead.
    static func cover(in answer: Data, of book: WindowBook) throws -> Int? {
        let title = WindowBook.plain(book.mainTitle)
        return try JSONDecoder().decode(Answer.self, from: answer).docs.compactMap(\.value).first {
            let found = WindowBook.plain($0.title)
            return $0.cover != nil && !found.isEmpty && (found.contains(title) || title.contains(found))
        }?.cover
    }
}

/// One entry of a catalogue's answer; nil when it is not as it should be, so that it does not spoil the others.
struct Readable<Entry: Decodable>: Decodable {
    let value: Entry?

    init(from decoder: any Decoder) throws { value = try? Entry(from: decoder) }
}

extension String {
    /// Its first words alone, for a search that has signs of its own. A citation read badly can go on for a page.
    var inWords: String { split { !$0.isLetter && !$0.isNumber && !"'-.".contains($0) }.prefix(12).map { $0.prefix(40) }.joined(separator: " ") }
    /// Safe between quotation marks in a search.
    var quoted: String { filter { $0 != "\"" && $0 != "\\" } }
}
