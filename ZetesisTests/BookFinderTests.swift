import Testing

struct BookFinderTests {
    private func book(_ id: Int64, _ title: String, by author: String = "") -> Book {
        Book(id: id, key: "\(id)", title: title, author: author, topic: "", tags: [], autoTopic: true, files: [], markdown: [],
             folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    /// Typed as it comes to mind: a word of the title, one of the author, without accents.
    @Test func wordsMayBeOfTheTitleAndOfTheAuthor() {
        let books = [book(1, "Μοτίβα και υφές", by: "Παπαδόπουλος"), book(2, "Μοτίβα", by: "Jones"), book(3, "Υφές", by: "Παπαδόπουλος")]
        #expect(BookFinder.find("μοτιβα παπαδοπουλος", in: books).named.map(\.id) == [1])
    }

    /// The index answers for the whole library: a book already found by its name came twice, and so did books that may not be chosen.
    @Test func aBookFoundByItsNameIsNotFoundAgainInItsPages() {
        let books = [book(1, "Texture"), book(2, "Gardens"), book(3, "Cloth")]
        let found = BookFinder.find("texture", in: books, pages: [3, 1, 9, 2])
        #expect(found.named.map(\.id) == [1])
        #expect(found.inside.map(\.id) == [3, 2])
    }

    /// Before anything is written all the books are there to look through, and nothing is said to be in their pages.
    @Test func nothingWrittenShowsTheLibrary() {
        let books = [book(1, "Texture"), book(2, "Gardens")]
        #expect(BookFinder.find(" ", in: books, pages: [2]) == .init(named: books, inside: []))
    }
}
