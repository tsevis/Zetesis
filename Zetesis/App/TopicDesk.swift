import Foundation
import Observation

/// What the books' vectors say about the topics: where guessed books belong, which groups could have a
/// topic of their own, which books wait on each topic's cart, and which books are alike. Worked out again, off the main thread, whenever the
/// books or their topics change. Without vectors (no llama.cpp or model) there is simply nothing to show.
@MainActor @Observable
final class TopicDesk {
    private(set) var advice: [TopicAdvice] = []
    private(set) var adviceByBook: [Int64: TopicAdvice] = [:]
    private(set) var groups: [TopicGroup] = []
    /// The books gathered for each topic's shelf, by topic.
    private(set) var carts: [String: BookCart] = [:]
    private(set) var hasVectors = false
    /// The vectors were looked for, whether there are any or not.
    private(set) var hasLooked = false
    @ObservationIgnored private var block: VectorBlock?
    @ObservationIgnored private var work: Task<Void, Never>?

    nonisolated static let similarBooks = 8
    /// Books less alike than this have little more in common than being books (the median pair of one
    /// topic's books in the library this was made on scores about 0.6).
    nonisolated static let similarEnough: Float = 0.6
    /// Several changes in a row are worked out once.
    private static let pause: Duration = .milliseconds(300)

    private struct Findings: Sendable {
        let block: VectorBlock
        let advice: [TopicAdvice]
        let groups: [TopicGroup]
        let carts: [BookCart]
    }

    func clear() {
        work?.cancel()
        (advice, adviceByBook, groups, carts, block, hasVectors) = ([], [:], [], [:], nil, false)
        hasLooked = false
    }

    func refresh(library: URL, books: [Int64: Book]) {
        work?.cancel()
        guard let database = LibraryLocation.bookVectors(for: library) else {
            clear()
            hasLooked = true
            return
        }
        work = Task { [weak self] in
            if self?.hasLooked == true { try? await Task.sleep(for: Self.pause) }
            guard !Task.isCancelled else { return }
            let computing = Task.detached(priority: .utility) { () -> Findings? in
                guard let block = try? BookVectorStore.load(database, books: Array(books.values)) else { return nil }
                let matrix = VectorMatrix(block)
                return Findings(block: block, advice: TopicAdvisor.suggestions(books: books, matrix: matrix),
                                groups: TopicGroups.find(books: books, matrix: matrix),
                                carts: BookCarts.fill(books: books, matrix: matrix))
            }
            let found = await withTaskCancellationHandler { await computing.value } onCancel: { computing.cancel() }
            // Vectors that could not be read (the engine is writing them) are read at the next refresh.
            guard !Task.isCancelled, let self else { return }
            hasLooked = true
            guard let found else { return }
            (block, advice, groups) = (found.block, found.advice, found.groups)
            carts = Dictionary(uniqueKeysWithValues: found.carts.map { ($0.topic, $0) })
            adviceByBook = Dictionary(uniqueKeysWithValues: found.advice.map { ($0.book, $0) })
            hasVectors = !found.block.ids.isEmpty
        }
    }

    /// The books most like `book`, best first.
    func similar(to book: Int64, limit: Int = TopicDesk.similarBooks) async -> [Int64] {
        guard let block else { return [] }
        return await Task.detached(priority: .userInitiated) {
            guard let query = VectorSearch.vector(of: book, in: block) else { return [] }
            return VectorSearch.nearest(query, in: [block], limit: limit + 1)
                .filter { $0.id != book && $0.score >= Self.similarEnough }.prefix(limit).map(\.id)
        }.value
    }

    /// The vote of the nearest books on each of `vectors`; nil without vectors of the library's own.
    func votes(on vectors: [[Float]], books: [Int64: Book]) async -> [TopicVote]? {
        guard hasVectors, let block else { return nil }
        return await Task.detached(priority: .userInitiated) { TopicAdvisor.votes(on: vectors, books: books, matrix: VectorMatrix(block)) }.value
    }

    /// The books most like `books` taken together, best first.
    func like(_ books: [Int64]) async -> [Int64] {
        guard let block else { return [] }
        return await Task.detached(priority: .userInitiated) {
            BookCarts.like(books, matrix: VectorMatrix(block)).map(\.book)
        }.value
    }

    /// The first books for a topic that has too few; without vectors by the words of their titles.
    func gather(_ question: TopicStart.Question, books: [Int64: Book]) async -> [Int64] {
        let block = hasVectors ? block : nil
        return await Task.detached(priority: .userInitiated) {
            TopicStart.gather(question, books: books, matrix: block.map { VectorMatrix($0) }).map(\.book)
        }.value
    }

    /// Where the books of `topic` would go without it.
    func adviceWithout(_ topic: String, books: [Int64: Book]) async -> [TopicAdvice] {
        guard let block else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let leaving = books.values.filter { $0.topic == topic }.map(\.id).sorted()
            return TopicAdvisor.advise(on: leaving, books: books, matrix: VectorMatrix(block), without: topic)
        }.value
    }
}
