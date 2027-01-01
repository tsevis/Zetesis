import Foundation
import Testing

struct PrivateCollectionTests {
    private func book(_ id: Int64, _ key: String, _ title: String, by author: String = "") -> Book {
        Book(id: id, key: key, title: title, author: author, topic: "Art", tags: [], autoTopic: false, files: [],
             markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    private static let library = "/Books"

    private func collection(_ books: Book...) -> PrivateCollection { PrivateCollection().adding(books, in: Self.library) }

    /// Catches a private book that shows itself again because its file was moved, or through a second copy of it.
    @Test func aBookStaysPrivateWhereverItsFileGoes() {
        let now = [book(1, "Moved/Justine", "Justine", by: "Sade"), book(2, "Novels/Justine-2", "justine", by: "SADE"),
                   book(3, "Novels/Justine-3", "Justine", by: "Durrell")]
        #expect(collection(book(1, "Novels/Justine", "Justine", by: "Sade")).ids(among: now, in: Self.library) == [1, 2])
    }

    /// Catches a private book of no known author that takes every book of the same title along with it.
    @Test func aBookWithoutAnAuthorIsKnownByItsFileOnly() {
        let books = [book(1, "A/Diary", "Diary"), book(2, "B/Diary", "Diary")]
        #expect(collection(books[0]).ids(among: books, in: Self.library) == [1])
    }

    /// Catches a private book of no known author that is back on the shelves once its file is in another folder; and a
    /// library that hides a book for one that another library has.
    @Test func aBookWithoutAnAuthorIsFollowedToAnotherFolder() {
        let hidden = collection(book(1, "A/Diary", "Diary")), now = [book(2, "B/Diary", "Diary"), book(3, "B/Letters", "Letters")]
        #expect(hidden.ids(among: now, in: Self.library) == [2])
        #expect(hidden.ids(among: now, in: "/Other").isEmpty)
    }

    /// Catches a followed book whose old place goes on hiding whatever has its file's name.
    @Test func whatWasFollowedHidesNoOther() {
        let moved = book(2, "B/Diary", "Diary"), another = book(3, "C/Diary", "Diary")
        let after = collection(book(1, "A/Diary", "Diary")).following([moved], in: Self.library, found: [:])
        #expect(after.ids(among: [moved, another], in: Self.library) == [2])
    }

    /// Catches a book that was taken out and stays hidden, by the entry of the place its file had before or of a copy.
    @Test func aBookTakenOutIsOutWhole() {
        let first = book(1, "A/Justine", "Justine", by: "Sade"), copy = book(2, "B/Justine", "Justine", by: "Sade")
        let other = book(3, "A/Diary", "Diary"), all = [first, copy, other]
        #expect(collection(first, copy, other).removing([copy], among: all, in: Self.library).ids(among: all, in: Self.library) == [3])
    }

    /// Catches a book of no known author that hides itself again after it was taken out in its new place, and one that is
    /// shown because another of the same name was taken out.
    @Test func aMovedBookTakenOutIsOut() {
        let moved = [book(2, "B/Diary", "Diary")]
        #expect(collection(book(1, "A/Diary", "Diary")).removing(moved, among: moved, in: Self.library).ids(among: moved, in: Self.library).isEmpty)
        let two = [book(1, "A/Diary", "Diary"), book(2, "B/Diary", "Diary")]
        #expect(collection(two[0], two[1]).removing([two[1]], among: two, in: Self.library).ids(among: two, in: Self.library) == [1])
        // Nor one of another library, which is not among these.
        let both = collection(two[0]).adding([two[1]], in: "/Other")
        #expect(both.removing([two[1]], among: [two[1]], in: "/Other").ids(among: [two[0]], in: Self.library) == [1])
    }

    /// Catches a collection kept by an earlier version that is not read any more.
    @Test func theCollectionOfAnEarlierVersionIsRead() throws {
        let kept = Data(#"{"collection":{"entries":[{"key":"A/Diary","title":"Diary","author":""}]}}"#.utf8)
        let vault = try JSONDecoder().decode(PrivateVault.self, from: kept)
        #expect(vault.collection.ids(among: [book(2, "B/Diary", "Diary")], in: Self.library) == [2])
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
