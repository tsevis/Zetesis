import Foundation

/// A book waiting on a cart, and how like the shelf's books it is (cosine similarity).
struct CartBook: Hashable, Sendable, Identifiable {
    let book: Int64
    let score: Float
    var id: Int64 { book }
}

/// The books gathered for one topic's shelf, the likeliest first.
struct BookCart: Hashable, Sendable, Identifiable {
    let topic: String
    /// Unsorted books and books whose topic is a guess: nobody decided where they stand.
    let books: [CartBook]
    /// Books a person filed under another topic. Shown only when asked for, and never moved with the rest.
    let filedByHand: [CartBook]
    var id: String { topic }
}

/// Gathers, for each topic, the books of other topics that are like its own.
///
/// TopicAdvisor asks a book's neighbours where it belongs, which never moves a group of alike books that
/// were filed together in the wrong place: they vote for each other. Here the topic is asked instead:
/// a book fits when it is as like the topic's books as those are like one another.
enum BookCarts {
    /// A book is measured against this many of the topic's books: those most like it.
    static let nearest = 5
    /// Fewer books than this do not say what a topic is about.
    static let fewestSeeds = 3
    /// Less alike than this, books have little more in common than being books (TopicDesk.similarEnough).
    static let alikeEnough: Float = 0.6
    /// A book fits when it is as like the topic's books as all but this share of them are like each other.
    static let leastAlikeShare = 0.25
    /// Books one cart holds; the rest wait for it to empty.
    static let largest = 30
    /// Books compared with the whole library in one matrix product.
    private static let batch = 256

    private struct Fit {
        let topic: String
        let score: Float
    }

    static func fill(books: [Int64: Book], matrix: VectorMatrix) -> [BookCart] {
        let known = matrix.ids.map { books[$0] }
        let sorted = known.indices.filter { row in known[row].map { !Topic.isUnsorted($0.topic) } ?? false }
        let shelves = Dictionary(grouping: sorted) { known[$0]?.topic ?? Topic.unsorted }
        /// How like its own topic's books each book is, and the other topic it is most like.
        var own = [Float?](repeating: nil, count: known.count)
        var best = [Fit?](repeating: nil, count: known.count)
        for topic in shelves.keys.sorted() {
            guard !Task.isCancelled else { return [] }
            let members = shelves[topic] ?? []
            guard let seeds = seeds(among: members, books: known) else { continue }
            let scores = likeness(to: seeds, matrix: matrix)
            let bar = max(alikeEnough, leastAlike(seeds.map { scores[$0] }))
            let inside = Set(members)
            for row in known.indices where known[row] != nil {
                if inside.contains(row) {
                    own[row] = scores[row]
                } else if scores[row] >= bar, scores[row] > best[row]?.score ?? -1 {
                    best[row] = Fit(topic: topic, score: scores[row])
                }
            }
        }
        return carts(known, own: own, best: best)
    }

    /// The books most like `chosen`, which are left out, best first.
    static func like(_ chosen: [Int64], matrix: VectorMatrix) -> [CartBook] {
        let rows = chosen.compactMap(matrix.row(of:))
        guard !rows.isEmpty else { return [] }
        let scores = likeness(to: rows, matrix: matrix)
        let left = Set(rows)
        return ranked(scores.indices.filter { !left.contains($0) && scores[$0] >= alikeEnough }
            .map { CartBook(book: matrix.ids[$0], score: scores[$0]) })
    }

    /// The books that say what a topic is about: those a person filed, where there are enough of them.
    /// The engine's guesses are what the carts question, so they are not asked.
    private static func seeds(among members: [Int], books: [Book?]) -> [Int]? {
        let filed = members.filter { books[$0]?.autoTopic == false }
        let seeds = filed.count >= fewestSeeds ? filed : members
        return seeds.count >= fewestSeeds ? seeds : nil
    }

    private static func carts(_ known: [Book?], own: [Float?], best: [Fit?]) -> [BookCart] {
        let waiting = known.indices.compactMap { row -> (topic: String, book: CartBook, isFiled: Bool)? in
            guard let fit = best[row], let book = known[row] else { return nil }
            let isFiled = !book.autoTopic && !Topic.isUnsorted(book.topic)
            // What a person filed is offered only where it fits better than where they put it.
            if isFiled, fit.score <= own[row] ?? -1 { return nil }
            return (fit.topic, CartBook(book: book.id, score: fit.score), isFiled)
        }
        return Dictionary(grouping: waiting, by: \.topic).map { topic, found in
            BookCart(topic: topic, books: ranked(found.filter { !$0.isFiled }.map(\.book)),
                     filedByHand: ranked(found.filter(\.isFiled).map(\.book)))
        }.sorted { $0.topic < $1.topic }
    }

    private static func ranked(_ books: [CartBook]) -> [CartBook] {
        Array(books.sorted { ($0.score, $1.book) > ($1.score, $0.book) }.prefix(largest))
    }

    /// The score that all but `leastAlikeShare` of these reach.
    private static func leastAlike(_ scores: [Float]) -> Float {
        let ordered = scores.sorted()
        return ordered.isEmpty ? 1 : ordered[Int(Double(ordered.count - 1) * leastAlikeShare)]
    }

    /// For every row, its mean similarity to the `nearest` of `seeds` most like it. A seed is not
    /// compared with itself, so its score says how like the other seeds it is.
    private static func likeness(to seeds: [Int], matrix: VectorMatrix) -> [Float] {
        let count = matrix.ids.count, kept = min(nearest, seeds.count)
        // Each row's best scores so far, the lowest first.
        var top = [Float](repeating: -.infinity, count: count * kept)
        for start in stride(from: 0, to: seeds.count, by: batch) {
            let asked = seeds[start..<min(start + batch, seeds.count)]
            let scores = matrix.similarities(to: asked.flatMap { matrix.vector($0) })
            for (n, seed) in asked.enumerated() {
                for row in 0..<count where row != seed {
                    let score = scores[n * count + row], first = row * kept
                    guard score > top[first] else { continue }
                    var slot = first
                    while slot + 1 < first + kept, top[slot + 1] < score {
                        top[slot] = top[slot + 1]
                        slot += 1
                    }
                    top[slot] = score
                }
            }
        }
        return (0..<count).map { row in
            let found = top[row * kept..<(row + 1) * kept].filter { $0 > -.infinity }
            return found.isEmpty ? 0 : found.reduce(0, +) / Float(found.count)
        }
    }
}
