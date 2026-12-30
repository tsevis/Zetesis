import Foundation

/// What the library lacks and what it has twice, as the engine works it out (EngineSwift/LibraryReport.swift).
struct LibraryReport: Codable, Sendable {
    /// A book that several books of the library cite and the library does not have.
    struct MissingBook: Codable, Identifiable, Hashable, Sendable {
        let id: String
        let title: String
        let author: String
        let place: String
        let publisher: String
        let year: String
        /// The books that name it; copies of one book count once.
        let count: Int
        let books: [Mention]
    }

    /// Where one book names a missing title.
    struct Mention: Codable, Hashable, Sendable {
        let book: Int64
        /// The page's rowid in the index.
        let rowid: Int64
        let page: Int
        let passage: String
    }

    enum Kind: String, Codable, CaseIterable, Sendable {
        case file, copy, text, edition, contained
    }

    /// Books that are one work: the same file, a copy of the same edition, much the same text in what may be one
    /// edition or two, two editions, or one inside another.
    struct DuplicateGroup: Codable, Hashable, Sendable {
        let kind: Kind
        let books: [Int64]
    }

    /// A book of the library that others of its books cite, and the imprint they give it. Copies are
    /// one book, named by the first of them.
    struct Cited: Codable, Hashable, Sendable {
        let book: Int64
        let by: [Int64]
        let publisher: String
        let year: String
    }

    let missing: [MissingBook]
    let cited: [Cited]
    let duplicates: [DuplicateGroup]

    static let empty = LibraryReport(missing: [], duplicates: [])

    init(missing: [MissingBook], cited: [Cited] = [], duplicates: [DuplicateGroup]) {
        (self.missing, self.cited, self.duplicates) = (missing, cited, duplicates)
    }

    /// A report made before the engine listed the cited books has none.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        missing = try values.decode([MissingBook].self, forKey: .missing)
        cited = try values.decodeIfPresent([Cited].self, forKey: .cited) ?? []
        duplicates = try values.decode([DuplicateGroup].self, forKey: .duplicates)
    }
}

extension LibraryReport.MissingBook {
    /// "Tufte, Edward R. The Visual Display of Quantitative Information. Cheshire, CT: Graphics Press, 1983."
    var citation: String {
        let printer = [place, publisher].filter { !$0.isEmpty }.joined(separator: ": ")
        let imprint = [printer, year].filter { !$0.isEmpty }.joined(separator: ", ")
        return [author, title, imprint].filter { !$0.isEmpty }
            .map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }

    /// The title without its subtitle.
    var mainTitle: String {
        title.split(separator: ":").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? title
    }
}

extension LibraryReport {
    /// The books of a group by what stays the same when the index is made again.
    static func key(of group: DuplicateGroup, books: [Int64: Book]) -> String {
        group.books.compactMap { books[$0]?.key }.sorted().joined(separator: "\n")
    }

    /// Without what the person hid, or a part of it (the engine may gather the same books otherwise), and without books that left the library since the report was made.
    func visible(books: [Int64: Book], hidden: Set<String>) -> LibraryReport {
        let refused = hidden.map { Set($0.split(separator: "\n").map(String.init)) }
        return LibraryReport(
            missing: missing.filter { !hidden.contains($0.id) },
            cited: cited.filter { books[$0.book] != nil },
            duplicates: duplicates.filter { group in
                let keys = Set(group.books.compactMap { books[$0]?.key })
                return keys.count == group.books.count && !refused.contains { keys.isSubset(of: $0) }
            })
    }
}
