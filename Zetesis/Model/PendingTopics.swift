import Foundation

/// Topics set by hand that the index does not hold yet, by book key.
///
/// The app shows a topic change at once, but the engine writes it to the index only at its next run,
/// which waits while another run (the background agent recognising scans) holds the lock. Every reload
/// of the index in between would otherwise put the books back under their old topics.
struct PendingTopics: Equatable, Sendable {
    let topics: [String: String]

    init(_ topics: [String: String] = [:]) {
        self.topics = topics
    }

    func setting(_ topic: String, for keys: [String]) -> PendingTopics {
        PendingTopics(topics.merging(keys.map { ($0, topic) }) { _, new in new })
    }

    /// The books as the person filed them, and what the index has still to catch up with.
    func applied(to books: [Book]) -> (books: [Book], pending: PendingTopics) {
        guard !topics.isEmpty else { return (books, self) }
        var still: [String: String] = [:]
        let shown = books.map { book -> Book in
            guard let topic = topics[book.key] else { return book }
            if book.topic == topic && !book.autoTopic { return book }
            still[book.key] = topic
            return book.with(topic: topic)
        }
        // A book that left the library has nothing left to wait for.
        return (shown, PendingTopics(still))
    }
}

extension SearchOutcome {
    /// The same results with each book as it is now (after a topic change, say).
    func with(books current: [Int64: Book]) -> SearchOutcome {
        SearchOutcome(
            text: text, query: query,
            titleMatches: titleMatches.map { current[$0.id] ?? $0 },
            hits: hits.map { BookHit(book: current[$0.book.id] ?? $0.book, pages: $0.pages, score: $0.score,
                                     matchesWords: $0.matchesWords) },
            elapsed: elapsed, meaningPages: meaningPages)
    }
}
