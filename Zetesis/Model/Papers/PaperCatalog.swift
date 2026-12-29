import Foundation

/// The papers among the library's items, as the engine finds them (Engine/papers.py).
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
    /// Where the paper lives on the internet, when it carries its number.
    var address: URL? {
        if !doi.isEmpty {
            return doi.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "https://doi.org/\($0)") }
        }
        return arxiv.isEmpty ? nil : URL(string: "https://arxiv.org/abs/\(arxiv)")
    }
}
