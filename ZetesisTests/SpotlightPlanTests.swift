import XCTest

final class SpotlightPlanTests: XCTestCase {
    private func book(_ id: Int64, _ title: String, topic: String = "") -> Book {
        Book(id: id, key: "k\(id)", title: title, author: "Lee", topic: topic, tags: [], autoTopic: false, files: ["\(id).pdf"],
             markdown: [], folder: nil, images: 0, pages: 100, added: .distantPast)
    }
    private func plan(_ books: [Book], hidden: Set<Int64> = [], notes: [String: String] = [:], library: String = "/A",
                      known: SpotlightPlan.Known = .nothing) -> SpotlightPlan {
        SpotlightPlan(books: books, hidden: hidden, notes: notes, library: library, known: known)
    }

    /// A book put behind the password must leave Spotlight, and one that is there must never enter it.
    func testAPrivateBookIsNotInSpotlight() {
        let first = plan([book(1, "Lace"), book(2, "Diary")], hidden: [2])
        XCTAssertEqual(first.add, ["k1"])
        XCTAssertNil(first.after.books["k2"])
        let open = plan([book(1, "Lace"), book(2, "Diary")], known: first.after)
        XCTAssertEqual(open.add, ["k2"])
        XCTAssertEqual(plan([book(1, "Lace"), book(2, "Diary")], hidden: [2], known: open.after).remove, ["k2"])
    }

    func testOnlyWhatChangedIsHandedOver() {
        let first = plan([book(1, "Lace"), book(2, "Gold"), book(3, "Ink")])
        XCTAssertTrue(plan([book(1, "Lace"), book(2, "Gold"), book(3, "Ink")], known: first.after).isEmpty)
        let next = plan([book(1, "Lace", topic: "Textiles"), book(2, "Gold")], notes: ["k2": "9"], known: first.after)
        XCTAssertEqual(next.add, ["k1", "k2"])
        XCTAssertEqual(next.remove, ["k3"])
        XCTAssertFalse(next.startsAnew)
    }

    /// Two libraries may have a book under the same key.
    func testAnotherLibraryStartsAnew() {
        let other = plan([book(1, "Lace")], library: "/B", known: plan([book(1, "Lace")]).after)
        XCTAssertTrue(other.startsAnew)
        XCTAssertEqual(other.add, ["k1"])
    }
}
