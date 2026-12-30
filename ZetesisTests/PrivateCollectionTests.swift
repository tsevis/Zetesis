import Foundation
import Testing

struct PrivateCollectionTests {
    private func book(_ id: Int64, _ key: String, _ title: String, by author: String = "") -> Book {
        Book(id: id, key: key, title: title, author: author, topic: "Art", tags: [], autoTopic: false, files: [],
             markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    /// Catches a private book that shows itself again because its file was moved, or through a second copy of it.
    @Test func aBookStaysPrivateWhereverItsFileGoes() {
        let collection = PrivateCollection().adding([book(1, "Novels/Justine", "Justine", by: "Sade")])
        let now = [book(1, "Moved/Justine", "Justine", by: "Sade"), book(2, "Novels/Justine-2", "justine", by: "SADE"),
                   book(3, "Novels/Justine-3", "Justine", by: "Durrell")]
        #expect(collection.ids(among: now) == [1, 2])
    }

    /// Catches a private book of no known author that takes every book of the same title along with it.
    @Test func aBookWithoutAnAuthorIsKnownByItsFileOnly() {
        let collection = PrivateCollection().adding([book(1, "A/Diary", "Diary")])
        #expect(collection.ids(among: [book(1, "A/Diary", "Diary"), book(2, "B/Diary", "Diary")]) == [1])
    }

    /// Catches a book that was taken out and stays hidden, by the entry of the place its file had before or of a copy.
    @Test func aBookTakenOutIsOutWhole() {
        let first = book(1, "A/Justine", "Justine", by: "Sade"), copy = book(2, "B/Justine", "Justine", by: "Sade")
        let other = book(3, "A/Diary", "Diary")
        let collection = PrivateCollection().adding([first, copy, other])
        #expect(collection.removing([copy]).ids(among: [first, copy, other]) == [3])
    }

    /// Catches a lock that opens with any password, or with none.
    @Test func onlyThePasswordOpens() throws {
        let password = try #require(PrivatePassword.make("κλειδί 7", rounds: 1000))
        #expect(password.matches("κλειδί 7"))
        #expect(!password.matches("κλειδι 7"))
        #expect(!password.matches(""))
    }

    /// Catches a password with accents that is refused because another keyboard composes them otherwise.
    @Test func anAccentIsTheSameHoweverItIsTyped() throws {
        let password = try #require(PrivatePassword.make("κλειδί".precomposedStringWithCanonicalMapping, rounds: 1000))
        #expect(password.hash != Data())
        #expect(password.matches("κλειδί".decomposedStringWithCanonicalMapping))
    }

    /// Catches two equal passwords kept alike, which a list of ready hashes would undo.
    @Test func equalPasswordsAreKeptDifferently() {
        #expect(PrivatePassword.make("same", rounds: 1000)?.hash != PrivatePassword.make("same", rounds: 1000)?.hash)
    }

    /// Catches a search on screen that goes on showing a book that was locked away.
    @Test func whatASearchFoundLeavesWithItsBook() {
        let (seen, hidden) = (book(1, "a", "A"), book(2, "b", "B"))
        let outcome = SearchOutcome(text: "x", query: "x", titleMatches: [seen, hidden],
                                    hits: [seen, hidden].map { BookHit(book: $0, pages: 1, score: 1, matchesWords: true) },
                                    elapsed: 0, meaningPages: nil).with(books: [1: seen])
        #expect(outcome.hits.map(\.id) == [1])
        #expect(outcome.titleMatches.map(\.id) == [1])
    }
}
