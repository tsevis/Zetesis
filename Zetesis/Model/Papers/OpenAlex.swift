import Foundation

/// OpenAlex, an open catalogue of scholarly works that knows which cites which. It is asked with the numbers (DOI) of
/// papers and, for those it does not find so, with their titles.
enum OpenAlex {
    /// A work as the catalogue has it.
    struct Work: Sendable, Hashable {
        let id: String, title: String
        let year: Int?
        /// In small letters, without the address before it.
        let doi: String
        let citedBy: Int
        let type: String
        /// The ids of the works it cites.
        let refers: [String]
        var authors: [String] = []
        var about = ""
        /// Its number at arXiv, where its pages are free.
        var arxiv = ""
        /// Its pages are free somewhere.
        var isFree = false

        var isBook: Bool { ["book", "monograph"].contains(type) }
    }

    struct Page: Sendable {
        /// How many works answer the question, on all its pages.
        let count: Int
        let works: [Work]
    }

    static let host = "api.openalex.org"
    /// As many as one question takes, and as many titles as leave each of them room on the page.
    static let mostNumbers = 50, mostTitles = 8, mostWorks = 100, pageSize = 200
    private static let titleAnswers = 100, mostFound = 50
    private static let brief = "id,doi,title,publication_year,cited_by_count,type"

    static func numbers(_ numbers: [String]) -> URL? {
        address(filter: "doi:" + numbers.map(plain).joined(separator: "|"), select: brief, size: mostNumbers * 2)
    }

    static func titles(_ titles: [String]) -> URL? {
        address(filter: "title.search:" + titles.map { "\"\(words($0))\"" }.joined(separator: "|"), select: brief, size: titleAnswers)
    }

    /// The works of these years on that cite one of `ids`, the newest first.
    static func citing(_ ids: [String], since year: Int, page: Int) -> URL? {
        address(filter: "cites:\(ids.joined(separator: "|")),publication_year:>\(year - 1)", select: brief + ",referenced_works", size: pageSize,
                more: [("sort", "publication_date:desc"), ("page", "\(page)")])
    }

    /// Who wrote these works, what they are about, and where they are free.
    static func details(_ ids: [String]) -> URL? {
        address(filter: "openalex:" + ids.joined(separator: "|"), select: brief + ",authorships,abstract_inverted_index,locations", size: mostWorks)
    }

    /// The works that a question of the person's is about, the nearest first.
    static func find(_ words: String, in field: WorkQuestion.Field) -> URL? {
        let filter = switch field {
        case .topic: "title_and_abstract.search:\(words)"
        case .title: "title.search:\(words)"
        // One person's name, with room for a middle one.
        case .author: "raw_author_name.search:\"\(words)\"~1"
        }
        return address(filter: filter, select: brief + ",authorships,locations,open_access", size: mostFound)
    }

    static func page(_ data: Data) throws -> Page {
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        return Page(count: answer.meta.count, works: answer.results.compactMap(\.value).map(\.work))
    }

    /// The number of a paper, as addresses and labels write it.
    static func doi(_ text: String) -> String {
        let small = text.lowercased()
        return small.range(of: "10.").map { String(small[$0.lowerBound...]) } ?? ""
    }

    private static func address(filter: String, select: String, size: Int, more: [(String, String)] = []) -> URL? {
        var address = URLComponents(string: "https://\(host)/works")
        address?.queryItems = ([("filter", filter), ("select", select), ("per_page", "\(size)")] + more).map { URLQueryItem(name: $0.0, value: $0.1) }
        // A plus sign would be read as a space.
        let query = address?.percentEncodedQuery?.replacing("+", with: "%2B")
        address?.percentEncodedQuery = query
        return address?.url
    }

    /// Nothing that ends a filter or joins two.
    private static func plain(_ number: String) -> String { number.filter { !"|, \"".contains($0) } }
    private static func words(_ title: String) -> String { title.split { !$0.isLetter && !$0.isNumber && !"'’-".contains($0) }.joined(separator: " ") }
}

// MARK: - What it answers

private extension OpenAlex {
    struct Answer: Decodable {
        struct Meta: Decodable { let count: Int }
        let meta: Meta
        let results: [Readable<Entry>]
    }

    struct Entry: Decodable {
        struct Authorship: Decodable {
            struct Author: Decodable { let display_name: String? }
            let author: Author?
        }
        struct Location: Decodable { let landing_page_url: String? }
        struct Access: Decodable { let is_oa: Bool? }

        let id: String, title: String
        let doi: String?, type: String?
        let publication_year: Int?, cited_by_count: Int?
        let referenced_works: [String]?
        let authorships: [Authorship]?
        let abstract_inverted_index: [String: [Int]]?
        let locations: [Location]?
        let open_access: Access?

        /// Any other number is a mistake of the catalogue.
        private static let years = 1000...9999

        var work: Work {
            let number = OpenAlex.doi(doi ?? "")
            let places = [number] + (locations ?? []).compactMap(\.landing_page_url)
            return Work(id: Self.name(id), title: title.withoutMarkup, year: publication_year.flatMap { Self.years.contains($0) ? $0 : nil }, doi: number, citedBy: cited_by_count ?? 0,
                        type: type ?? "", refers: (referenced_works ?? []).map(Self.name), authors: (authorships ?? []).compactMap(\.author?.display_name),
                        about: about, arxiv: places.lazy.compactMap(ArXiv.number).first ?? "", isFree: open_access?.is_oa ?? false)
        }

        /// The catalogue gives an abstract as the places of its words.
        private var about: String {
            (abstract_inverted_index ?? [:]).flatMap { word, places in places.map { ($0, word) } }.sorted { $0.0 < $1.0 }.map(\.1)
                .joined(separator: " ").withoutMarkup
        }

        private static func name(_ address: String) -> String { address.split(separator: "/").last.map(String.init) ?? address }
    }
}

/// arXiv, where the pages of a paper are free for anyone to read.
enum ArXiv {
    static let host = "arxiv.org"

    private static let ownNumbers = "10.48550/arxiv."

    /// The number in an address or in a DOI of arXiv, without its version.
    static func number(in text: String) -> String? {
        guard isOfArXiv(text), let found = text.firstMatch(of: /(?:[0-9]{4}\.[0-9]{4,5}|[a-zA-Z-]+(?:\.[A-Za-z]{2})?\/[0-9]{7})(?![0-9])/) else { return nil }
        return String(found.output)
    }

    private static func isOfArXiv(_ text: String) -> Bool {
        if text.lowercased().contains(ownNumbers) { return true }
        guard let place = URL(string: text)?.host()?.lowercased() else { return false }
        return place == host || place.hasSuffix("." + host)
    }

    static func page(_ number: String) -> URL? { URL(string: "https://\(host)/abs/\(number)") }
    static func pdf(_ number: String) -> URL? { URL(string: "https://\(host)/pdf/\(number)") }
    static func isOwn(_ address: URL) -> Bool { address.isSafe(on: [host]) }
}

private extension String {
    private static let signs = ["&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&amp;": "&"]

    /// Titles come with the marks of a web page, in italics or as mathematics.
    var withoutMarkup: String {
        let bare = replacing(/<\/?[a-zA-Z][^<>]*>/, with: "")
        return ["&lt;", "&gt;", "&quot;", "&#39;", "&amp;"].reduce(bare) { $0.replacing($1, with: Self.signs[$1] ?? "") }
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
