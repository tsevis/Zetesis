import Foundation

/// The papers among the library's items, as the engine finds them (EngineSwift/Papers.swift).
struct PaperCatalog: Codable, Sendable {
    /// What the engine read of one paper.
    struct Entry: Codable, Hashable, Sendable {
        let book: Int64
        /// It carries enough of the marks of a paper; the rest are only perhaps papers, and the person is asked.
        let sure: Bool
        let title: String
        let author: String
        let year: String
        let doi: String
        let arxiv: String
        /// The library's papers that its list of works names.
        let cites: [Int64]
        /// Its abstract; nil from an engine that did not read them.
        var about: String?
        /// The number of its first page, after what an archive put before it.
        var front: Int?
        /// The person wrote its title, authors and year.
        var isCorrected: Bool?
    }

    /// A work that several papers list and the library does not have.
    struct MissingWork: Codable, Identifiable, Hashable, Sendable {
        let id: String
        let title: String
        let author: String
        let year: String
        let by: [Int64]
    }

    let papers: [Entry]
    let missing: [MissingWork]

    static let empty = PaperCatalog(papers: [], missing: [])
}

extension PaperCatalog.Entry {
    /// With the label the person gave it. An item the engine did not take for a paper has only that.
    static func corrected(_ entry: Self?, of book: Int64, _ label: StudyRecord.Correction) -> Self {
        Self(book: book, sure: entry?.sure ?? true, title: label.title, author: label.author, year: label.year, doi: entry?.doi ?? "",
             arxiv: entry?.arxiv ?? "", cites: entry?.cites ?? [], about: entry?.about, front: entry?.front, isCorrected: true)
    }

    /// Where the paper lives on the internet, when it carries its number.
    var address: URL? {
        if !doi.isEmpty {
            return doi.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "https://doi.org/\($0)") }
        }
        return arxiv.isEmpty ? nil : URL(string: "https://arxiv.org/abs/\(arxiv)")
    }
}
