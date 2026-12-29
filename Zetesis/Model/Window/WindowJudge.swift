import Foundation

/// Whether a book belongs in a topic's window, and how high.
///
/// Two things are asked of a book, of different witnesses. That it matters: the library's own books cite it, or many
/// university courses assign it. And that it belongs to the topic: its nearest books in meaning are of the topic, and so
/// are the books that cite it; or librarians file it under the topic's own heading, which is how a topic of a few books
/// gets a window. Who cites a book says little of its topic by itself, and its words less. How this was measured:
/// documents/shop-window.md.
struct WindowJudge: Sendable {
    /// The library's topics of books, by book.
    let topics: [Int64: String]
    let words: TopicWords

    /// What is known of a book.
    struct Evidence: Sendable {
        private(set) var book: WindowBook
        /// Where the library's books name it.
        let mentions: [LibraryReport.Mention]
        /// The vote of the nearest books; nil where there is no model to compare with.
        let vote: TopicVote?
        /// Librarians file it under the topic's own heading, and what it says agrees (`SubjectHeadings`).
        let isOfHeading: Bool
        /// The words it was compared by, and what they mean; nil where there is no model.
        let about: String, vector: [Float]?
        /// The words of its title and what tells its work, kept: every topic asks for them.
        fileprivate let words: Set<String>
        let work: WindowBook.Work

        init(book: WindowBook, mentions: [LibraryReport.Mention], vote: TopicVote?, isOfHeading: Bool = false, about: String = "", vector: [Float]? = nil) {
            (self.book, self.mentions, self.vote, self.isOfHeading) = (book, mentions, vote, isOfHeading)
            (self.about, self.vector) = (about, vector)
            (words, work) = (TopicWords.words(book.mainTitle), book.work)
            self.book.citedBy = mentions.count
        }
    }

    /// The share of the citing books in the verdict; the rest is the vote's.
    static let citingWeight = 0.3
    static let enough = 0.45
    /// A book further than this from every book of the library is about something else.
    static let closeEnough: Float = 0.6
    /// Where one book alone names it, the rest must be surer: the two witnesses together, or the vote by itself.
    static let closeAlone: Float = 0.65, enoughAlone = 0.65, votedAlone = 0.7
    /// A title with the word that makes the topic needs less of a vote: mosaics may stand under History too.
    static let closeByWord: Float = 0.65, votedByWord = 0.5, sureByWord = 0.8
    /// So many university courses say that a book matters, where no book of the library names it.
    static let coreCourses = 50
    /// How surely a book of the topic's own heading belongs to it.
    static let sureByHeading = 0.75
    private static let citedWeight = 1.3, taughtWeight = 0.35, mostCourses = 300

    /// The books for a topic's window, best first, without those the person said are not about it.
    func window(_ topic: String, of books: [Evidence], without refused: RefusedBooks = .none) -> [WindowBook] {
        chosen(topic, of: books, without: refused).map(\.book)
    }

    /// The same, with what is known of them.
    func chosen(_ topic: String, of books: [Evidence], without refused: RefusedBooks = .none) -> [Evidence] {
        let defining = words.defining(topic)
        var kept: [Evidence] = []
        let ranked = books.filter { !refused.takes($0) }.compactMap { one in score(one, in: topic, defining: defining).map { (one, $0) } }
            .sorted { ($0.1, $1.0.book.id) > ($1.1, $0.0.book.id) }
        for (one, _) in ranked where !kept.contains(where: { one.work.isSame(as: $0.work) }) { kept.append(one) }
        return kept
    }

    private func score(_ one: Evidence, in topic: String, defining: Set<String>) -> Double? {
        let count = one.mentions.count
        let byHeading = one.isOfHeading && (count > 0 || one.book.courses >= Self.coreCourses) ? Self.sureByHeading * Double(one.vote?.closeness ?? 0) : nil
        let byVote = count > 0 ? fit(one, in: topic, defining: defining) : nil
        guard let fit = [byHeading, byVote].compactMap(\.self).max() else { return nil }
        let weight = log1p(Double(count)) * Self.citedWeight + log1p(Double(min(one.book.courses, Self.mostCourses))) * Self.taughtWeight
        return weight * fit
    }

    /// How surely it belongs to the topic; nil when it does not surely enough.
    private func fit(_ one: Evidence, in topic: String, defining: Set<String>) -> Double? {
        let cited = Double(one.mentions.count { topics[$0.book] == topic }) / Double(one.mentions.count)
        guard let vote = one.vote else { return agrees(one, on: topic) ? cited : nil }
        let closeness = Double(vote.closeness), share = vote.shares[topic, default: 0], isAlone = one.mentions.count == 1
        let hasWord = !defining.isDisjoint(with: one.words)
        if hasWord, vote.closeness >= Self.closeByWord, !isAlone || share >= Self.votedByWord {
            return max(share, Self.sureByWord) * closeness
        }
        let both = share * (1 - Self.citingWeight) + cited * Self.citingWeight
        let leads = share > 0 && vote.shares.values.allSatisfy { $0 <= share }
        guard leads, both >= Self.enough, vote.closeness >= (isAlone ? Self.closeAlone : Self.closeEnough) else { return nil }
        return !isAlone || both >= Self.enoughAlone || share >= Self.votedAlone ? both * closeness : nil
    }

    /// Without a model: only where two weak witnesses say the same, the citing books and the words of the title.
    private func agrees(_ one: Evidence, on topic: String) -> Bool {
        let counts = one.mentions.reduce(into: [String: Int]()) { counts, mention in topics[mention.book].map { counts[$0, default: 0] += 1 } }
        guard one.mentions.count > 1, let most = counts.values.max(), counts[topic] == most else { return false }
        return words.likeliest(for: one.book.title) == topic
    }
}
