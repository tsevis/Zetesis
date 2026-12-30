import Foundation

/// A topic a book could go under, and its share of the vote.
struct TopicChoice: Hashable, Sendable {
    let topic: String
    let share: Double
}

/// The topics the books nearest to a book have, likeliest first.
struct TopicAdvice: Hashable, Sendable, Identifiable {
    let book: Int64
    let choices: [TopicChoice]
    /// The vote is clear enough to act on without asking.
    let isClear: Bool
    var id: Int64 { book }
}

/// Every topic's share of the vote on a text that is no book of the library, and how near its nearest book is.
struct TopicVote: Sendable {
    let shares: [String: Double]
    let closeness: Float
}

/// Where a book belongs, by the vote of the books nearest to it in meaning. A guess does not vouch for the next guess:
/// where enough books of a topic were placed by a person, only those vote for it. The engine files books by the same
/// vote (EngineSwift/Witnesses.swift), and hears the topics' names too. The thresholds: documents/topics.md.
enum TopicAdvisor {
    static let neighbours = 15
    static let closenessPower = 12.0
    static let guessWeight = 0.5
    static let clearVote = 0.6
    static let closeEnough: Float = 0.65
    static let choicesOffered = 3
    /// So many books placed by a person say what a topic is.
    static let fewestPlaced = 3
    /// Books compared with the whole library in one matrix product.
    private static let batch = 256

    /// Advice on each of `wanted` that has a vector, never offering `excluded`.
    static func advise(on wanted: [Int64], books: [Int64: Book], matrix: VectorMatrix,
                       without excluded: String? = nil) -> [TopicAdvice] {
        let known = matrix.ids.map { books[$0] }
        let voters = voters(among: known, without: excluded)
        let rows = wanted.compactMap(matrix.row(of:))
        var advice: [TopicAdvice] = []
        for start in stride(from: 0, to: rows.count, by: batch) {
            guard !Task.isCancelled else { return [] }
            let asked = rows[start..<min(start + batch, rows.count)]
            let scores = matrix.similarities(to: asked.flatMap { matrix.vector($0) })
            for (n, row) in asked.enumerated() {
                let near = nearest(voters, scores: scores[n * known.count..<(n + 1) * known.count], excluding: row)
                advice.append(vote(of: near, books: known, on: matrix.ids[row]))
            }
        }
        return advice
    }

    /// The vote on each of `vectors`, of unit length: books that are not in the library.
    static func votes(on vectors: [[Float]], books: [Int64: Book], matrix: VectorMatrix) -> [TopicVote] {
        let known = matrix.ids.map { books[$0] }
        let voters = voters(among: known)
        return stride(from: 0, to: vectors.count, by: batch).flatMap { start in
            let asked = vectors[start..<min(start + batch, vectors.count)]
            let scores = matrix.similarities(to: Array(asked.joined()))
            return asked.indices.map { n in
                let first = (n - start) * known.count
                let near = nearest(voters, scores: scores[first..<first + known.count], excluding: nil)
                return TopicVote(shares: shares(of: near, books: known), closeness: near.first?.score ?? 0)
            }
        }
    }

    /// Books whose topic is a guess the neighbours clearly disagree with, and unsorted books with any
    /// choice to offer. A topic a person chose or confirmed is never questioned.
    static func suggestions(books: [Int64: Book], matrix: VectorMatrix) -> [TopicAdvice] {
        let guessed = books.values.filter(\.autoTopic).map(\.id).sorted()
        return advise(on: guessed, books: books, matrix: matrix).filter { advice in
            guard let book = books[advice.book], let first = advice.choices.first else { return false }
            return Topic.isUnsorted(book.topic) || (advice.isClear && first.topic != book.topic)
        }
    }

    /// The books that say what their topics are about.
    private static func voters(among books: [Book?], without excluded: String? = nil) -> [Int] {
        let placed = books.reduce(into: [String: Int]()) { count, book in if let book, book.isPlaced { count[book.topic, default: 0] += 1 } }
        return books.indices.filter { row in
            guard let book = books[row], !Topic.isUnsorted(book.topic), book.topic != excluded else { return false }
            return book.isPlaced || placed[book.topic, default: 0] < fewestPlaced
        }
    }

    private static func nearest(_ voters: [Int], scores: ArraySlice<Float>, excluding row: Int?) -> [(row: Int, score: Float)] {
        var best: [(row: Int, score: Float)] = []
        for voter in voters where voter != row {
            let score = scores[scores.startIndex + voter]
            guard best.count < neighbours || score > best[best.count - 1].score else { continue }
            best.insert((voter, score), at: best.firstIndex { $0.score < score } ?? best.count)
            if best.count > neighbours { best.removeLast() }
        }
        return best
    }

    private static func vote(of near: [(row: Int, score: Float)], books: [Book?], on book: Int64) -> TopicAdvice {
        let shares = shares(of: near, books: books)
        guard !shares.isEmpty else { return TopicAdvice(book: book, choices: [], isClear: false) }
        let ranked = shares.map { TopicChoice(topic: $0.key, share: $0.value) }
            .sorted { ($0.share, $1.topic) > ($1.share, $0.topic) }
        return TopicAdvice(book: book, choices: Array(ranked.prefix(choicesOffered)),
                           isClear: ranked[0].share >= clearVote && near[0].score >= closeEnough)
    }

    private static func shares(of near: [(row: Int, score: Float)], books: [Book?]) -> [String: Double] {
        var votes: [String: Double] = [:]
        for (row, score) in near {
            guard let voter = books[row] else { continue }
            votes[voter.topic, default: 0] += pow(Double(max(score, 0)), closenessPower) * (voter.isPlaced ? 1 : guessWeight)
        }
        let total = votes.values.reduce(0, +)
        return total > 0 ? votes.mapValues { $0 / total } : [:]
    }
}
