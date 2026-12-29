import XCTest

final class TopicAdvisorTests: XCTestCase {
    private static let dims = 4

    private func book(_ id: Int64, _ topic: String, auto: Bool = false, title: String = "") -> Book {
        Book(id: id, key: "\(id)", title: title, author: "", topic: topic, tags: [], autoTopic: auto, files: [],
             markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    private func matrix(_ vectors: [Int64: [Float]]) -> VectorMatrix {
        TestVectors.matrix(vectors, dims: Self.dims)
    }

    private func indexed(_ books: [Book]) -> [Int64: Book] {
        Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
    }

    func testABookAmongTextilesIsClearlyTextiles() {
        let books = indexed([book(1, "Textiles"), book(2, "Textiles"), book(3, "Maths"), book(4, "", auto: true)])
        let advice = TopicAdvisor.advise(on: [4], books: books, matrix: matrix(
            [1: [1, 0.1, 0, 0], 2: [1, 0.2, 0, 0], 3: [0.1, 1, 0, 0], 4: [1, 0.15, 0, 0]]))
        XCTAssertEqual(advice.first?.choices.first?.topic, "Textiles")
        XCTAssertEqual(advice.first?.isClear, true)
    }

    func testABookBetweenTwoTopicsOffersBothAndDecidesNeither() {
        let books = indexed([book(1, "Textiles"), book(2, "Maths"), book(3, "", auto: true)])
        let advice = TopicAdvisor.advise(on: [3], books: books,
                                         matrix: matrix([1: [1, 0, 0, 0], 2: [0, 1, 0, 0], 3: [1, 1, 0, 0]]))
        XCTAssertEqual(Set(advice.first?.choices.map(\.topic) ?? []), ["Textiles", "Maths"])
        XCTAssertEqual(advice.first?.isClear, false)
    }

    /// With one topic in the library the vote is unanimous for any book, however foreign.
    func testAStrangerIsNotClearlyTheOnlyTopic() {
        let books = indexed([book(1, "Textiles"), book(2, "", auto: true)])
        let advice = TopicAdvisor.advise(on: [2], books: books,
                                         matrix: matrix([1: [1, 0, 0, 0], 2: [0.55, 0, 0.84, 0]]))
        XCTAssertEqual(advice.first?.isClear, false)
    }

    /// Dissolving a topic asks where its books go: the topic itself would win every vote.
    func testADissolvedTopicIsNotOfferedToItsOwnBooks() {
        let books = indexed([book(1, "Old"), book(2, "Old"), book(3, "Textiles")])
        let advice = TopicAdvisor.advise(on: [1], books: books, matrix: matrix(
            [1: [1, 0, 0, 0], 2: [1, 0, 0, 0], 3: [1, 0.1, 0, 0]]), without: "Old")
        XCTAssertEqual(advice.first?.choices.map(\.topic), ["Textiles"])
    }

    /// Books on type filled Human Machine Interface, each voted there by the ones before it.
    func testGuessesDoNotVouchForOneAnother() {
        let right = (1...3).map { book(Int64($0), "HCI") }, wrong = (4...9).map { book(Int64($0), "HCI", auto: true) }
        let type = (10...12).map { book(Int64($0), "Type") }
        let vectors = Dictionary(uniqueKeysWithValues: (1...12).map { n -> (Int64, [Float]) in
            (Int64(n), n < 4 ? [0, 1, 0, 0] : n < 10 ? [1, 0, 0, 0] : [1, 0.3, 0, 0])
        })
        let found = TopicAdvisor.suggestions(books: indexed(right + wrong + type), matrix: matrix(vectors))
        XCTAssertEqual(Set(found.map(\.book)), Set(4...9))
        XCTAssertEqual(found.first?.choices.first?.topic, "Type")
    }

    func testAFolderOfTheTopicsNameIsAPersonsWord() {
        func filed(_ key: String) -> Book {
            Book(id: 1, key: key, title: "", author: "", topic: "Τυπογραφία", tags: [], autoTopic: true, files: [], markdown: [],
                 folder: nil, images: 0, pages: 1, added: .distantPast)
        }
        XCTAssertTrue(filed("Books/ΤΥΠΟΓΡΑΦΙΑ/Ruder").isPlaced)
        XCTAssertFalse(filed("Books/Ruder").isPlaced)
        XCTAssertFalse(filed("Books/Τυπογραφία").isPlaced)
    }

    func testOnlyGuessedTopicsAreQuestioned() {
        let near: [Float] = [1, 0.1, 0, 0]
        let books = indexed([book(1, "Textiles"), book(2, "Textiles"), book(3, "Maths", auto: true),
                             book(4, "Maths"), book(5, "Textiles", auto: true)])
        let found = TopicAdvisor.suggestions(books: books, matrix: matrix([1: near, 2: near, 3: near, 4: near, 5: near]))
        XCTAssertEqual(found.map(\.book), [3])
    }

    /// Twelve film books filed under Digital Art among books on other things.
    func testFilmBooksInsideAnotherTopicAreFoundAndNamedByTheirTitles() {
        let film = (1...12).map { book(Int64($0), "Digital Art", title: "Film editing \($0)") }
        let code = (13...40).map { book(Int64($0), "Digital Art", title: "Generative code \($0)") }
        let vectors = TestVectors.cloud(film.map(\.id), around: [1, 0, 0, 0])
            .merging(TestVectors.cloud(code.map(\.id), around: [0, 1, 0, 0])) { a, _ in a }
        let groups = TopicGroups.find(books: indexed(film + code), matrix: matrix(vectors))
        let found = groups.first { $0.words.contains("film") }
        XCTAssertEqual(Set(found?.books ?? []), Set(film.map(\.id)))
        XCTAssertEqual(found?.topic, "Digital Art")
    }

    /// The heart of the topic "Film" is a cluster too, and its telling word is "film".
    func testATopicIsNotProposedInsideItself() {
        let film = (1...12).map { book(Int64($0), "Film", title: "Film editing \($0)") }
        let code = (13...40).map { book(Int64($0), "Film", title: "Generative code \($0)") }
        let vectors = TestVectors.cloud(film.map(\.id), around: [1, 0, 0, 0])
            .merging(TestVectors.cloud(code.map(\.id), around: [0, 1, 0, 0])) { a, _ in a }
        let groups = TopicGroups.find(books: indexed(film + code), matrix: matrix(vectors))
        XCTAssertFalse(groups.contains { $0.words.contains("film") })
    }

    /// Scans named by catalogue number cluster too, but nobody could say what such a group is.
    func testAGroupWhoseTitlesShareNothingIsNotProposed() {
        let scans = (1...12).map { book(Int64($0), "Digital Art", title: "gre_\($0)") }
        let code = (13...40).map { book(Int64($0), "Digital Art", title: "Generative code \($0)") }
        let vectors = TestVectors.cloud(scans.map(\.id), around: [1, 0, 0, 0])
            .merging(TestVectors.cloud(code.map(\.id), around: [0, 1, 0, 0])) { a, _ in a }
        let groups = TopicGroups.find(books: indexed(scans + code), matrix: matrix(vectors))
        XCTAssertTrue(groups.contains { $0.words.contains("code") })
        XCTAssertFalse(groups.contains { $0.books.contains(1) })
    }

    /// Groups change a little with every new book: a refused one must not come back for that.
    func testARefusedGroupStaysRefusedWhenItGrows() {
        let refused: [Set<String>] = [["a", "b", "c", "d"]]
        XCTAssertTrue(TopicGroups.isDismissed(["a", "b", "c", "d", "e", "f"], dismissed: refused))
        XCTAssertFalse(TopicGroups.isDismissed(["a", "x", "y", "z"], dismissed: refused))
    }

    /// "decoratorsassist01lond" is a scan's code, "book" says nothing, and "textile" repeats "textiles".
    func testAGroupIsNamedByWordsThatSaySomething() {
        let titles = ["Textiles of India", "African textiles book", "Textile book", "decoratorsassist01lond", "decoratorsassist02lond"]
        let found = TopicGroups.naming(titles.map(TopicGroups.words), frequency: ["textiles": 2, "textile": 1], library: 100)
        XCTAssertEqual(found, ["textiles"])
    }

    func testRenamingLeavesGuessesAsGuesses() {
        let moves = TopicMove.renaming("Old", to: "New", books: [book(1, "Old"), book(2, "Old", auto: true), book(3, "Else")])
        XCTAssertEqual(moves, [TopicMove(key: "1", topic: "New", auto: false, isRename: true), TopicMove(key: "2", topic: "New", auto: true, isRename: true)])
    }

    func testDissolvingMarksNothingAsChecked() {
        let advice = [TopicAdvice(book: 1, choices: [TopicChoice(topic: "Textiles", share: 0.9)], isClear: true),
                      TopicAdvice(book: 2, choices: [TopicChoice(topic: "Maths", share: 0.4)], isClear: false)]
        let moves = TopicMove.dissolving("Old", books: [book(1, "Old"), book(2, "Old"), book(3, "Old")], advice: advice,
                                         unsorted: "")
        XCTAssertEqual(moves, [TopicMove(key: "1", topic: "Textiles", auto: true), TopicMove(key: "2", topic: "", auto: true),
                               TopicMove(key: "3", topic: "", auto: true)])
    }

    func testUndoPutsBackTheTopicAndWhetherItWasChecked() {
        XCTAssertEqual(TopicMove.restoring([book(1, "Old", auto: true), book(2, "Else")]),
                       [TopicMove(key: "1", topic: "Old", auto: true), TopicMove(key: "2", topic: "Else", auto: false)])
    }
}
