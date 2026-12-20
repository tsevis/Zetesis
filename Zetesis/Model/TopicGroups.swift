import Accelerate
import Foundation

/// Books inside one topic that belong together and could have a topic of their own.
struct TopicGroup: Hashable, Sendable, Identifiable {
    let topic: String
    let books: [Int64]
    /// The words that set the group's titles apart, the most telling first.
    let words: [String]
    var id: String { "\(topic)|\(books.first ?? 0)|\(books.count)" }
}

/// Finds such groups: k-means inside each topic, keeping only the clusters a person would recognise.
/// Most clusters are not: they are kept when the books nearest to their members are mostly members too,
/// and when the titles share words that can name the group.
enum TopicGroups {
    static let smallestGroup = 8
    static let smallestTopic = 2 * smallestGroup
    /// About this many books per cluster are looked for.
    static let clusterSize = 40
    static let neighboursChecked = 10
    static let neighboursInside: Float = 0.6
    static let titlesNamed = 0.5
    /// A cluster that is nearly all of its topic is the topic.
    static let largestShare = 0.8
    static let namingWords = 5
    private static let starts: UInt64 = 4
    private static let rounds = 40

    static func find(books: [Int64: Book], matrix: VectorMatrix) -> [TopicGroup] {
        let titles = books.mapValues { words(in: $0.title) }
        let frequency = titles.values.reduce(into: [String: Int]()) { counts, words in
            for word in words { counts[word, default: 0] += 1 }
        }
        let topics = Dictionary(grouping: matrix.ids.indices.filter { books[matrix.ids[$0]] != nil }) { row in
            books[matrix.ids[row]]?.topic ?? Topic.unsorted
        }
        var groups: [TopicGroup] = []
        for (topic, rows) in topics where rows.count >= smallestTopic {
            guard !Task.isCancelled else { return [] }
            for cluster in clusters(of: rows, matrix: matrix)
            where cluster.count >= smallestGroup && Double(cluster.count) <= largestShare * Double(rows.count) {
                let ids = cluster.map { matrix.ids[$0] }
                guard let name = naming(ids.map { titles[$0] ?? [] }, frequency: frequency, library: books.count),
                      // Named by a word of the topic's own name, it is the heart of that topic, not another.
                      words(in: topic).isDisjoint(with: name),
                      neighboursInside(cluster, matrix: matrix) >= neighboursInside else { continue }
                groups.append(TopicGroup(topic: topic, books: ids, words: name))
            }
        }
        return groups.sorted { ($0.books.count, $1.id) > ($1.books.count, $0.id) }
    }

    /// Whether the person said no to a group that was mostly these books: groups shift a little as books come.
    static func isDismissed(_ keys: [String], dismissed: [Set<String>]) -> Bool {
        dismissed.contains { refused in 2 * keys.count { refused.contains($0) } >= keys.count }
    }

    /// The words most telling of these titles, or nil when they do not cover enough of them.
    static func naming(_ titles: [Set<String>], frequency: [String: Int], library: Int) -> [String]? {
        let counts = titles.reduce(into: [String: Int]()) { counts, words in
            for word in words { counts[word, default: 0] += 1 }
        }
        let telling = counts.filter { $0.value > 1 }
            .map { (word: $0.key, weight: Double($0.value) * log(Double(library) / Double(frequency[$0.key] ?? 1))) }
            .sorted { ($0.weight, $1.word) > ($1.weight, $0.word) }
            .reduce(into: [String]()) { chosen, next in
                // "textile" adds nothing to "textiles".
                if chosen.count < namingWords && !says(next.word, oneOf: chosen) { chosen.append(next.word) }
            }
        guard !telling.isEmpty else { return nil }
        let named = titles.count { $0.contains { says($0, oneOf: telling) } }
        return Double(named) >= titlesNamed * Double(titles.count) ? telling : nil
    }

    /// Whether the word, or a longer or shorter form of it, is among `words`.
    private static func says(_ word: String, oneOf words: [String]) -> Bool {
        words.contains { $0.hasPrefix(word) || word.hasPrefix($0) }
    }

    /// Words on the covers of books about anything.
    private static let generic: Set<String> = [
        "book", "books", "work", "works", "containing", "guide", "handbook", "volume", "edition", "complete",
        "collection", "introduction", "with", "from", "their", "into", "your", "illustrated", "livre", "buch",
    ]

    /// The title's telling words. Words with digits in them are codes of scans, not words.
    static func words(in title: String) -> Set<String> {
        let parts = title.lowercased().split { !$0.isLetter && !$0.isNumber }
        return Set(parts.filter { $0.count >= 4 && $0.allSatisfy(\.isLetter) }.map(String.init)).subtracting(generic)
    }

    /// How many of each member's nearest books, of the whole library, are members (0...1).
    private static func neighboursInside(_ members: [Int], matrix: VectorMatrix) -> Float {
        let inside = Set(members)
        let checked = min(neighboursChecked, members.count - 1)
        let scores = matrix.similarities(to: members.flatMap { matrix.vector($0) })
        let width = matrix.ids.count
        let found = members.enumerated().reduce(0) { total, member in
            let own = scores[member.offset * width..<(member.offset + 1) * width]
            let near = own.enumerated().filter { $0.offset != member.element }
                .sorted { $0.element > $1.element }.prefix(checked)
            return total + near.count { inside.contains($0.offset) }
        }
        return Float(found) / Float(members.count * checked)
    }

    // MARK: - k-means

    /// The best of a few runs from different, but always the same, starting books.
    private static func clusters(of rows: [Int], matrix: VectorMatrix) -> [[Int]] {
        let k = max(2, rows.count / clusterSize + 1)
        let points = rows.flatMap { matrix.vector($0) }
        let runs = (1...starts).map { run(points, count: rows.count, k: k, dims: matrix.dims, seed: $0) }
        guard let best = runs.max(by: { $0.fit < $1.fit }) else { return [] }
        return Dictionary(grouping: rows.indices) { best.labels[$0] }.values.map { $0.map { rows[$0] } }
    }

    private static func run(_ points: [Float], count: Int, k: Int, dims: Int, seed: UInt64) -> (labels: [Int], fit: Float) {
        var random = SeededGenerator(state: seed)
        var centres = Array((0..<count).shuffled(using: &random).prefix(k)).flatMap { points[$0 * dims..<($0 + 1) * dims] }
        var labels: [Int] = []
        var fit: Float = 0
        for _ in 0..<rounds {
            let assigned = assign(points, count: count, centres: centres, k: k, dims: dims)
            fit = assigned.fit
            if assigned.labels == labels { break }
            labels = assigned.labels
            centres = means(points, labels: labels, previous: centres, k: k, dims: dims)
        }
        return (labels, fit)
    }

    private static func assign(_ points: [Float], count: Int, centres: [Float], k: Int, dims: Int) -> (labels: [Int], fit: Float) {
        var upright = [Float](repeating: 0, count: centres.count)
        vDSP_mtrans(centres, 1, &upright, 1, vDSP_Length(dims), vDSP_Length(k))
        var scores = [Float](repeating: 0, count: count * k)
        vDSP_mmul(points, 1, upright, 1, &scores, 1, vDSP_Length(count), vDSP_Length(k), vDSP_Length(dims))
        var fit: Float = 0
        let labels = (0..<count).map { point in
            let (label, score) = vDSP.indexOfMaximum(scores[point * k..<(point + 1) * k])
            fit += score
            return Int(label)
        }
        return (labels, fit)
    }

    /// Each cluster's mean direction; a cluster left empty keeps its centre.
    private static func means(_ points: [Float], labels: [Int], previous: [Float], k: Int, dims: Int) -> [Float] {
        var sums = [Float](repeating: 0, count: k * dims)
        for (point, label) in labels.enumerated() {
            let range = label * dims..<(label + 1) * dims
            vDSP.add(sums[range], points[point * dims..<(point + 1) * dims], result: &sums[range])
        }
        return (0..<k).flatMap { cluster in
            let range = cluster * dims..<(cluster + 1) * dims
            let norm = vDSP.sumOfSquares(sums[range]).squareRoot()
            return norm > 0 ? vDSP.divide(sums[range], norm) : Array(previous[range])
        }
    }
}

/// SplitMix64: the same groups every time, so a proposal does not change from one launch to the next.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
