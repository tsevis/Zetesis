import Testing

struct TopicStartTests {
    private static let dims = 4
    private static let film: [Float] = [1, 0, 0, 0]
    private static let code: [Float] = [0, 1, 0, 0]

    private func book(_ id: Int64, _ topic: String = "Digital", title: String = "") -> Book {
        Book(id: id, key: "\(id)", title: title, author: "", topic: topic, tags: [], autoTopic: false, files: [],
             markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    private func indexed(_ books: [Book]) -> [Int64: Book] { Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) }) }

    private func gather(_ readings: [TopicStart.Reading], shelf: [Int64] = [], refused: [Int64] = [], books: [Book],
                        vectors: [Int64: [Float]]?) -> [Int64] {
        TopicStart.gather(.init(topic: "Cinema", readings: readings, shelf: shelf, refused: refused), books: indexed(books),
                          matrix: vectors.map { TestVectors.matrix($0, dims: Self.dims) }).map(\.book)
    }

    /// An empty shelf had no help at all: no cart gathers for fewer than three books.
    @Test func anEmptyShelfIsOfferedTheBooksNearItsName() {
        let found = gather([.init(words: ["cinema"], vectors: [Self.film])], books: [book(1), book(2), book(3)],
                           vectors: [1: Self.code, 2: [1, 0.2, 0, 0], 3: [1, 0.5, 0, 0]])
        #expect(found == [2, 3])
    }

    /// A Greek name lies near the wrong English books; the heading's own must not wait behind all of those.
    @Test func everyReadingHasItsBooksAmongTheFirst() {
        let vectors: [Int64: [Float]] = [1: Self.code, 2: [0.05, 1, 0, 0], 3: [0.1, 1, 0, 0], 4: [1, 0.9, 0, 0]]
        let found = gather([.init(words: [], vectors: [Self.code]), .init(words: [], vectors: [Self.film])],
                           books: (1...4).map { book($0) }, vectors: vectors)
        #expect(found.prefix(2) == [1, 4])
    }

    /// A topic on the algorithms of patterns was half filled with books on ornament, which the heading of "pattern" brought.
    @Test func aHeadingIsAskedOnlyWhereTheNameFindsNothingNear() {
        let heading = TopicStart.Reading(words: [], vectors: [Self.film], isHeading: true)
        let books = [book(1), book(2)], vectors: [Int64: [Float]] = [1: [0.2, 1, 0, 0], 2: Self.film]
        #expect(gather([.init(words: [], vectors: [Self.code]), heading], books: books, vectors: vectors) == [1])
        let far: [Float] = [0, 0.55, 0.835, 0]
        #expect(gather([.init(words: [], vectors: [far]), heading], books: books, vectors: vectors) == [1, 2])
    }

    /// Of two books as near, the one like a refused book comes after the other.
    @Test func aRefusedBookStaysAwayAndSendsItsLikeBack() {
        let vectors: [Int64: [Float]] = [1: [1, 0.5, 0, 0], 2: [1, 0, 0.5, 0], 9: [0.5, 1, 0, 0]]
        let reading = TopicStart.Reading(words: [], vectors: [Self.film])
        let books = [book(1), book(2), book(9)]
        #expect(gather([reading], refused: [9], books: books, vectors: vectors) == [2, 1])
    }

    /// Three books say what the shelf is about, whatever it is called.
    @Test func threeBooksSpeakInPlaceOfTheName() {
        let shelf = (1...3).map { book($0, "Cinema") }
        let vectors: [Int64: [Float]] = [1: Self.code, 2: [0.05, 1, 0, 0], 3: [0.1, 1, 0, 0], 4: Self.film, 5: [0.2, 1, 0, 0]]
        let found = gather([.init(words: [], vectors: [Self.film])], shelf: [1, 2, 3], books: shelf + [book(4), book(5)], vectors: vectors)
        #expect(found == [5])
    }

    /// Without the model there are only the words of the titles, and a form of the word must do.
    @Test func withoutVectorsTheTitlesAnswer() {
        let books = [book(1, title: "Algorithms in C"), book(2, title: "Pattern algorithm design"), book(3, title: "Gardens")]
        #expect(gather([.init(words: ["Pattern algorithms"])], books: books, vectors: nil) == [2, 1])
    }
}
