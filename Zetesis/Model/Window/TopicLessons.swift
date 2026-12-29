import Foundation

/// What the person taught the shop window about a topic: in which words to ask about it, and which books are not about it.
struct TopicLessons: Codable, Equatable, Sendable {
    /// A book that is not about the topic, and what it says it is about.
    struct Refusal: Codable, Equatable, Identifiable, Sendable {
        let book: WindowBook
        let about: String
        var id: String { book.id }
    }

    /// The words the person asks with, when they are not the ones Zetesis picks.
    var words: [String]?
    private(set) var refused: [Refusal] = []

    var isEmpty: Bool { words == nil && refused.isEmpty }

    func refusing(_ book: WindowBook, about: String) -> TopicLessons {
        var taught = self
        taught.refused = refused.filter { $0.id != book.id } + [Refusal(book: book, about: about)]
        return taught
    }

    func forgetting(_ refusal: Refusal) -> TopicLessons {
        var taught = self
        taught.refused.removeAll { $0.id == refusal.id }
        return taught
    }

    func asking(with words: [String]?) -> TopicLessons {
        var taught = self
        taught.words = words
        return taught
    }

    /// With what another topic was taught, when it takes this one's name.
    func joined(with other: TopicLessons) -> TopicLessons {
        let known = Set(refused.map(\.id))
        return TopicLessons(words: words ?? other.words, refused: refused + other.refused.filter { !known.contains($0.id) })
    }
}

extension [String: TopicLessons] {
    /// A topic with a new name, or merged into another, keeps what was taught of it. The old name keeps it too: the
    /// change may be undone.
    func renaming(_ name: String, to target: String) -> Self {
        guard let taught = self[name] else { return self }
        return merging([target: taught]) { $0.joined(with: $1) }
    }
}

/// The books that are not about a topic, as the judge compares others with them.
struct RefusedBooks: Sendable {
    /// Books so alike are about the same thing: one "no" takes them all. How this was measured: documents/shop-window.md.
    static let alike: Float = 0.75

    private let ids: Set<String>
    private let works: [WindowBook.Work]
    private let vectors: [[Float]]

    static let none = RefusedBooks([], vectors: [:])

    /// - Parameter vectors: what the refusals say they are about, by its text; without a model there are none, and a
    ///   refusal takes its own book alone.
    init(_ refusals: [TopicLessons.Refusal], vectors: [String: [Float]]) {
        ids = Set(refusals.map(\.id))
        works = refusals.map(\.book.work)
        self.vectors = refusals.compactMap { vectors[$0.about] }
    }

    func takes(_ one: WindowJudge.Evidence) -> Bool {
        if ids.isEmpty { return false }
        if ids.contains(one.book.id) { return true }
        if let vector = one.vector, vectors.contains(where: { SubjectHeadings.likeness($0, vector) >= Self.alike }) { return true }
        let work = one.book.work
        return works.contains { $0.isSame(as: work) }
    }
}
