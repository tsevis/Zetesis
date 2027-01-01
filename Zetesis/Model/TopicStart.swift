import Foundation

/// The first books for a topic that has too few to say what it is about: BookCarts asks for three.
/// Until then its name speaks for it, and the books already put there. Why it is so: documents/first-three-books.md.
enum TopicStart {
    /// One way to understand the name: its words, and what they mean where there is a model.
    struct Reading: Sendable {
        let words: [String]
        var vectors: [[Float]] = []
        /// A librarians' heading for the reading before it: asked only where that one is near no book.
        var isHeading = false
    }

    struct Question: Sendable {
        let topic: String
        /// The person's own words first, then the name, then the headings librarians have for it.
        let readings: [Reading]
        /// The books on the shelf, and those that are not for it.
        let shelf: [Int64], refused: [Int64]
    }

    /// So many books say what a shelf is about.
    static let enough = BookCarts.fewestSeeds
    /// A shelf that was begun is helped until it has so many; from then on its own cart does (BookCarts).
    static let settled = 12
    /// Farther than this from a name, a book has nothing to do with it.
    private static let nearName: Float = 0.5
    /// A name this near some book speaks for itself, and no heading is asked for it.
    private static let clearName: Float = 0.65
    /// What a title with all the words of a name adds to its likeness.
    private static let wordsWorth: Float = 0.15
    /// How much the likeness to a refused book takes away.
    private static let refusalWorth: Float = 0.2
    /// More books than these are not looked through.
    private static let longest = 120

    /// Books for the topic's shelf, the likeliest first. Those a person filed elsewhere are among them.
    static func gather(_ question: Question, books: [Int64: Book], matrix: VectorMatrix?) -> [CartBook] {
        let out = Set(question.shelf + question.refused)
        let open = books.values.filter { $0.topic != question.topic && !out.contains($0.id) }.sorted { $0.id < $1.id }
        let shelf = likeness(to: question.shelf, matrix)
        let refused = nearest(to: question.refused.compactMap { vector(of: $0, matrix) }, matrix)
        /// Best first, without those that `score` has nothing to say about.
        func ranked(_ score: (Book) -> Float?) -> [CartBook] {
            let found = open.compactMap { book in
                score(book).map { CartBook(book: book.id, score: $0 - refusalWorth * max(refused[book.id] ?? 0, 0)) }
            }
            return Array(found.sorted { ($0.score, $1.book) > ($1.score, $0.book) }.prefix(longest))
        }
        let alike = ranked { book in shelf[book.id].flatMap { $0 >= BookCarts.alikeEnough ? $0 : nil } }
        if question.shelf.count >= enough, !alike.isEmpty { return alike }
        var isClear = false
        let named = question.readings.compactMap { reading -> [CartBook]? in
            if reading.isHeading, isClear { return nil }
            let meant = nearest(to: reading.vectors, matrix), stems = reading.words.flatMap(words).map(stem)
            isClear = open.contains { meant[$0.id] ?? 0 >= clearName }
            return ranked { book in
                let said = share(of: stems, in: book.title), near = meant[book.id] ?? 0
                return near >= nearName || said > 0 ? near + wordsWorth * said : nil
            }
        }
        return inTurn([alike] + named)
    }

    /// The first of each list, then the second of each: no reading of a name has to wait behind all of another's books.
    private static func inTurn(_ lists: [[CartBook]]) -> [CartBook] {
        let all = (0..<(lists.map(\.count).max() ?? 0)).flatMap { place in lists.compactMap { place < $0.count ? $0[place] : nil } }
        var seen: Set<Int64> = []
        return Array(all.filter { seen.insert($0.book).inserted }.prefix(longest))
    }

    // MARK: Meaning

    private static func vector(of book: Int64, _ matrix: VectorMatrix?) -> [Float]? {
        matrix.flatMap { matrix in matrix.row(of: book).map { Array(matrix.vector($0)) } }
    }

    /// How like the nearest of `vectors` each book is.
    private static func nearest(to vectors: [[Float]], _ matrix: VectorMatrix?) -> [Int64: Float] {
        guard let matrix, !vectors.isEmpty else { return [:] }
        let count = matrix.ids.count, scores = matrix.similarities(to: Array(vectors.joined()))
        return byBook(matrix, (0..<count).map { row in vectors.indices.map { scores[$0 * count + row] }.max() ?? 0 })
    }

    private static func likeness(to shelf: [Int64], _ matrix: VectorMatrix?) -> [Int64: Float] {
        guard let matrix, case let rows = shelf.compactMap(matrix.row(of:)), !rows.isEmpty else { return [:] }
        return byBook(matrix, BookCarts.likeness(to: rows, matrix: matrix))
    }

    private static func byBook(_ matrix: VectorMatrix, _ scores: [Float]) -> [Int64: Float] {
        Dictionary(zip(matrix.ids, scores)) { first, _ in first }
    }

    // MARK: Words

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }
            .map(String.init).filter { $0.count > 2 }
    }

    /// Without its last letters, where the forms of a word differ: "algorithms" and "algorithm", «μοτίβα» and «μοτίβο».
    private static func stem(_ word: String) -> String { word.count < 5 ? word : String(word.dropLast(word.count < 7 ? 1 : 2)) }

    private static func share(of stems: [String], in title: String) -> Float {
        guard !stems.isEmpty else { return 0 }
        let words = words(title)
        return Float(stems.count { stem in words.contains { $0.hasPrefix(stem) } }) / Float(stems.count)
    }
}
