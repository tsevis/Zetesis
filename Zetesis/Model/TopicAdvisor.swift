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

/// Where a book belongs, by the vote of the books nearest to it in meaning. The engine files new books
/// by the same rule (Engine/classify_new.py, resembling), where the thresholds are explained.
enum TopicAdvisor {
    static let neighbours = 15
    static let closenessPower = 12.0
    static let guessWeight = 0.5
    static let clearVote = 0.6
    static let closeEnough: Float = 0.7
    static let choicesOffered = 3
    /// Books compared with the whole library in one matrix product.
    private static let batch = 256

    /// Advice on each of `wanted` that has a vector, never offering `excluded`.
    static func advise(on wanted: [Int64], books: [Int64: Book], matrix: VectorMatrix,
                       without excluded: String? = nil) -> [TopicAdvice] {
        let known = matrix.ids.map { books[$0] }
        let voters = known.indices.filter { row in
            known[row].map { !Topic.isUnsorted($0.topic) && $0.topic != excluded } ?? false
        }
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

    /// Books whose topic is a guess the neighbours clearly disagree with, and unsorted books with any
    /// choice to offer. A topic a person chose or confirmed is never questioned.
    static func suggestions(books: [Int64: Book], matrix: VectorMatrix) -> [TopicAdvice] {
        let guessed = books.values.filter(\.autoTopic).map(\.id).sorted()
        return advise(on: guessed, books: books, matrix: matrix).filter { advice in
            guard let book = books[advice.book], let first = advice.choices.first else { return false }
            return Topic.isUnsorted(book.topic) || (advice.isClear && first.topic != book.topic)
        }
    }

    private static func nearest(_ voters: [Int], scores: ArraySlice<Float>, excluding row: Int) -> [(row: Int, score: Float)] {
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
        var votes: [String: Double] = [:]
        for (row, score) in near {
            guard let voter = books[row] else { continue }
            votes[voter.topic, default: 0] += pow(Double(max(score, 0)), closenessPower) * (voter.autoTopic ? guessWeight : 1)
        }
        let total = votes.values.reduce(0, +)
        guard total > 0 else { return TopicAdvice(book: book, choices: [], isClear: false) }
        let ranked = votes.map { TopicChoice(topic: $0.key, share: $0.value / total) }
            .sorted { ($0.share, $1.topic) > ($1.share, $0.topic) }
        return TopicAdvice(book: book, choices: Array(ranked.prefix(choicesOffered)),
                           isClear: ranked[0].share >= clearVote && near[0].score >= closeEnough)
    }
}
