import Testing

struct BookCartTests {
    private static let dims = 4
    private static let film: [Float] = [1, 0, 0, 0]
    private static let code: [Float] = [0, 1, 0, 0]
    private static let cloth: [Float] = [0, 0, 1, 0]

    private func book(_ id: Int64, _ topic: String, auto: Bool = false) -> Book {
        Book(id: id, key: "\(id)", title: "", author: "", topic: topic, tags: [], autoTopic: auto, files: [],
             markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    private func books(_ ids: ClosedRange<Int64>, _ topic: String, auto: Bool = false) -> [Book] {
        ids.map { book($0, topic, auto: auto) }
    }

    private func indexed(_ books: [Book]) -> [Int64: Book] {
        Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
    }

    private func matrix(_ vectors: [Int64: [Float]]) -> VectorMatrix {
        TestVectors.matrix(vectors, dims: Self.dims)
    }

    /// The same vector for each id: the middle of the cloud `TestVectors.cloud` makes around `centre`.
    private func middle(_ ids: ClosedRange<Int64>, of centre: [Float]) -> [Int64: [Float]] {
        Dictionary(uniqueKeysWithValues: ids.map { ($0, centre.map { $0 + 0.06 }) })
    }

    private func cart(_ topic: String, in carts: [BookCart]) -> BookCart? { carts.first { $0.topic == topic } }

    /// The case the feature is for: the vote of a book's neighbours never moves these, because their
    /// neighbours are each other.
    @Test func filmBooksGuessedIntoAnotherTopicWaitOnTheCinemaCart() {
        let library = indexed(books(1...5, "Cinema") + books(11...16, "Digital") + books(21...26, "Digital", auto: true))
        let vectors = TestVectors.cloud(Array(1...5), around: Self.film)
            .merging(TestVectors.cloud(Array(11...16), around: Self.code)) { $1 }
            .merging(middle(21...26, of: Self.film)) { $1 }
        let carts = BookCarts.fill(books: library, matrix: matrix(vectors))
        #expect(Set(cart("Cinema", in: carts)?.books.map(\.book) ?? []) == Set(21...26))
        #expect(cart("Digital", in: carts) == nil)
    }

    /// Guessed books must not say what a topic is: the film books guessed into Digital would otherwise
    /// call Cinema's own guessed film books over to Digital.
    @Test func guessesDoNotSayWhatATopicIs() {
        let library = indexed(books(1...5, "Cinema") + books(6...8, "Cinema", auto: true)
            + books(11...16, "Digital") + books(21...26, "Digital", auto: true))
        let vectors = TestVectors.cloud(Array(1...8), around: Self.film)
            .merging(TestVectors.cloud(Array(11...16), around: Self.code)) { $1 }
            .merging(middle(21...26, of: Self.film)) { $1 }
        #expect(cart("Digital", in: BookCarts.fill(books: library, matrix: matrix(vectors))) == nil)
    }

    /// What a person filed is theirs: it is kept apart from the books the cart may move.
    @Test func aBookFiledByHandIsKeptApart() {
        let library = indexed(books(1...5, "Cinema") + books(11...16, "Digital") + [book(20, "Digital")])
        let vectors = TestVectors.cloud(Array(1...5), around: Self.film)
            .merging(TestVectors.cloud(Array(11...16), around: Self.code)) { $1 }
            .merging(middle(20...20, of: Self.film)) { $1 }
        let cinema = cart("Cinema", in: BookCarts.fill(books: library, matrix: matrix(vectors)))
        #expect(cinema?.books.map(\.book) == [])
        #expect(cinema?.filedByHand.map(\.book) == [20])
    }

    /// A topic whose books have little in common would take in half the library without a floor.
    @Test func aLooseTopicGathersNothing() {
        let library = indexed(books(1...3, "Odds") + [book(9, "", auto: true)])
        let vectors: [Int64: [Float]] = [1: Self.film, 2: Self.code, 3: Self.cloth, 9: [1, 1, 1, 0]]
        #expect(BookCarts.fill(books: library, matrix: matrix(vectors)) == [])
    }

    /// Book 30 is like the books of both topics, and more like the textiles: without the rule it would
    /// wait on two carts, and be moved twice by whoever empties both.
    @Test func aBookWaitsOnTheCartOfTheTopicItIsMostLike() {
        let library = indexed(books(1...5, "Cinema") + books(11...15, "Textiles") + [book(30, "", auto: true)])
        let vectors: [Int64: [Float]] = [
            1: [1, 0.6, 0, 0], 2: [1, -0.6, 0, 0], 3: [1, 0, 0, 0.6], 4: [1, 0, 0, -0.6], 5: [1, 0.4, 0, 0.4],
            11: [1, 0, 1, 0.6], 12: [1, 0, 1, -0.6], 13: [1, 0.6, 1, 0], 14: [1, -0.6, 1, 0], 15: [1, 0, 1, 0],
            30: [1, 0, 0.5, 0],
        ]
        let carts = BookCarts.fill(books: library, matrix: matrix(vectors))
        #expect(carts.filter { $0.books.contains { $0.book == 30 } }.map(\.topic) == ["Textiles"])
    }

    @Test func booksLikeAFewChosenOnesLeaveOutTheChosenAndTheStrangers() {
        let vectors = TestVectors.cloud(Array(1...6), around: Self.film)
            .merging(TestVectors.cloud(Array(11...14), around: Self.code)) { $1 }
        let found = BookCarts.like([1, 2], matrix: matrix(vectors))
        #expect(Set(found.map(\.book)) == [3, 4, 5, 6])
    }

    /// A cart that rolls out of the window goes to places left of zero, where a remainder is negative: its wheels
    /// would be drawn from outside their sheet, that is not at all, and turn against the way they roll.
    @Test func wheelsTurnTheWayTheCartRollsAndNeverVanish() {
        let step = 2 * Double.pi * CartWheel.radius / CartWheel.spokes / Double(CartWheel.turns)
        let turns = (-40...40).map { CartWheel.turn(at: (Double($0) + 0.5) * step) }
        #expect(turns.allSatisfy { (0..<CartWheel.turns).contains($0) })
        #expect(zip(turns, turns.dropFirst()).allSatisfy { ($0 + 1) % CartWheel.turns == $1 })
    }
}
