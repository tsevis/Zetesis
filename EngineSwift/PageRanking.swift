/// Books by how much of what they say answers a question, from the pages that match (Engine/ranking.py). The app ranks
/// with the same formula (Ranking.swift).
struct PageRanking {
    private static let k = 1.2, b = 0.75

    private let average: Double, pages: [Int64: Int64]

    /// Read once for many questions.
    init(_ db: Database) throws {
        let mean = try db.run("SELECT avg(pages) FROM books").first?.first
        average = if case .real(let value) = mean, value != 0 { value } else { 1 }
        pages = Dictionary(try db.run("SELECT id, pages FROM books").compactMap { row in row[0].integer.map { ($0, row[1].integer ?? 0) } }) { $1 }
    }

    private func score(_ hits: Int, pages: Int64) -> Double {
        let norm = Self.k * (1 - Self.b + Self.b * Double(pages) / max(average, 1))
        return Double(hits) * (Self.k + 1) / (Double(hits) + norm)
    }

    /// Every book with a match, best first.
    func books(_ db: Database, matching query: String) throws -> [Int64] {
        let rows = try db.run("SELECT rowid FROM pages_fts WHERE pages_fts MATCH ?", [.string(query)])
        let hits = rows.compactMap { $0[0].integer.map { $0 >> IndexSchema.pageBits } }.tally
        let scored = hits.pairs.enumerated().map { (n: $0.offset, book: $0.element.0, hits: $0.element.1, score: score($0.element.1, pages: pages[$0.element.0] ?? 1)) }
        return scored.sorted { ($1.score, $1.hits, $0.n) < ($0.score, $0.hits, $1.n) }.map(\.book)
    }
}
