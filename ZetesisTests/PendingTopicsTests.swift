import XCTest

/// A topic set by hand is shown at once, before the engine has written it to the index. A reload of the
/// index in between (the background agent's run can last hours) must not put the book back under its
/// old topic, and the results on screen must show the book where it now is.
final class PendingTopicsTests: XCTestCase {
    private func book(_ id: Int64, topic: String, auto: Bool = true) -> Book {
        Book(id: id, key: "\(id)", title: "\(id)", author: "", topic: topic, tags: [], autoTopic: auto, files: [],
             markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    func testABookFiledByHandKeepsItsNewTopicUntilTheIndexHasIt() {
        let pending = PendingTopics().adding([TopicMove(key: "1", topic: "Art", auto: false)])
        let reloaded = pending.applied(to: [book(1, topic: "Maths"), book(2, topic: "Maths")])
        XCTAssertEqual(reloaded.books.map(\.topic), ["Art", "Maths"])
        XCTAssertEqual(reloaded.books.map(\.autoTopic), [false, true])
        XCTAssertEqual(reloaded.pending, pending)
        XCTAssertTrue(reloaded.pending.applied(to: [book(1, topic: "Art", auto: false)]).pending.moves.isEmpty)
    }

    /// Renaming a topic must not make its guessed books look checked while the index catches up.
    func testAGuessMovedWithItsTopicIsStillAGuess() {
        let pending = PendingTopics().adding([TopicMove(key: "1", topic: "Numbers", auto: true)])
        let reloaded = pending.applied(to: [book(1, topic: "Maths")])
        XCTAssertEqual(reloaded.books.map(\.topic), ["Numbers"])
        XCTAssertEqual(reloaded.books.map(\.autoTopic), [true])
    }

    /// A change the engine could not write is taken back, but not the newer one made while it was trying.
    func testAFailedChangeDoesNotTakeBackANewerOne() {
        let failed = TopicMove(key: "1", topic: "Art", auto: false)
        let newer = TopicMove(key: "1", topic: "Maths", auto: false)
        XCTAssertTrue(PendingTopics().adding([failed]).dropping([failed]).moves.isEmpty)
        XCTAssertEqual(PendingTopics().adding([failed]).adding([newer]).dropping([failed]).moves, ["1": newer])
    }

    func testResultsShowTheBooksAsTheyAreNow() {
        let old = book(1, topic: "Maths")
        let outcome = SearchOutcome(text: "x", query: "x", titleMatches: [old],
                                    hits: [BookHit(book: old, pages: 3, score: 1, matchesWords: true)],
                                    elapsed: 0, meaningPages: nil)
        let now = outcome.with(books: [1: old.with(topic: "Art")])
        XCTAssertEqual(now.hits.map(\.book.topic), ["Art"])
        XCTAssertEqual(now.hits.map(\.pages), [3])
        XCTAssertEqual(now.titleMatches.map(\.topic), ["Art"])
    }
}
