import Foundation

/// Topic changes made in the app that the index does not hold yet, by book key.
///
/// The app shows a change at once, but the engine writes it to the index only at its next run,
/// which waits while another run (the background agent recognising scans) holds the lock. Every reload
/// of the index in between would otherwise put the books back under their old topics.
struct PendingTopics: Equatable, Sendable {
    let moves: [String: TopicMove]

    init(_ moves: [String: TopicMove] = [:]) {
        self.moves = moves
    }

    func adding(_ new: [TopicMove]) -> PendingTopics {
        PendingTopics(moves.merging(new.map { ($0.key, $0) }) { _, new in new })
    }

    /// Without changes that could not be saved, unless the book has been moved again since.
    func dropping(_ failed: [TopicMove]) -> PendingTopics {
        let failed = Dictionary(failed.map { ($0.key, $0) }) { _, last in last }
        return PendingTopics(moves.filter { failed[$0.key] != $0.value })
    }

    /// Books already on screen, with the changes made. Nothing is ticked off: only the index can show
    /// that it has caught up, and these books may carry a change it has not seen.
    func shown(on books: [Book]) -> [Book] { applied(to: books).books }

    /// The books of the index as the person filed them, and what it has still to catch up with.
    func applied(to books: [Book]) -> (books: [Book], pending: PendingTopics) {
        guard !moves.isEmpty else { return (books, self) }
        var still: [String: TopicMove] = [:]
        let shown = books.map { book -> Book in
            guard let move = moves[book.key] else { return book }
            if book.topic == move.topic && book.autoTopic == move.auto { return book }
            still[book.key] = move
            return book.with(topic: move.topic, auto: move.auto)
        }
        // A book that left the library has nothing left to wait for.
        return (shown, PendingTopics(still))
    }
}

extension SearchOutcome {
    /// The same results with each book as it is now (after a topic change, say), without those that are no longer shown.
    func with(books current: [Int64: Book]) -> SearchOutcome {
        SearchOutcome(
            text: text, query: query,
            titleMatches: titleMatches.compactMap { current[$0.id] },
            hits: hits.compactMap { hit in
                current[hit.book.id].map { BookHit(book: $0, pages: hit.pages, score: hit.score, matchesWords: hit.matchesWords) }
            },
            elapsed: elapsed, meaningPages: meaningPages)
    }
}
