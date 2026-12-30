import Foundation

/// Finds what could stand in the shop window, and brings to each book the evidence it is judged by (WindowJudge).
/// The internet only proposes: a book goes further when the library's own pages name it, or when it is on the core list
/// of the topic's own heading.
struct WindowSearch: Sendable {
    typealias Evidence = WindowJudge.Evidence

    /// The nearest books' vote on each text; nil where there is no model, or no vectors, to compare with.
    typealias Compare = @Sendable ([String]) async throws -> [TopicVote]?
    /// What the texts mean; nil where there is no model.
    typealias Embed = @Sendable ([String]) async throws -> [[Float]]?

    struct Answer: Sendable {
        var toBuy: [Evidence] = [], free: [Evidence] = []
        /// What a service said when it did not answer.
        var trouble: String?
    }

    let web: OpenWeb
    let library: URL
    let compare: Compare
    let embed: Embed

    /// The headings each topic's name stands for; none without a model.
    func headings(of topics: [String]) async throws -> [String: [String]] {
        let parts = topics.map(SubjectHeadings.parts)
        guard let known = try await knownHeadings(), let vectors = try await embed(parts.flatMap(\.self)) else { return [:] }
        var at = 0
        return zip(topics, parts).reduce(into: [:]) { found, one in
            found[one.0] = known.naming(Array(vectors[at..<at + one.1.count]))
            at += one.1.count
        }
    }

    private func knownHeadings() async throws -> SubjectHeadings? { try await embed(SubjectHeadings.all).map(SubjectHeadings.init) }

    /// What the refused books say they are about, by their words; none without a model.
    func meanings(of refusals: [TopicLessons.Refusal]) async throws -> [String: [Float]] {
        let texts = Array(Set(refusals.map(\.about))).filter { !$0.isEmpty }.sorted()
        guard !texts.isEmpty, let vectors = try await embed(texts) else { return [:] }
        return Dictionary(zip(texts, vectors)) { first, _ in first }
    }

    /// The books the report misses, which need no internet.
    func weigh(_ missing: [LibraryReport.MissingBook]) async throws -> [Evidence] {
        let books = missing.map(WindowBook.init)
        let texts = books.map { "\($0.title). \($0.author)" }
        let votes = try await compare(texts), vectors = votes == nil ? nil : try await embed(texts)
        return zip(books, missing).enumerated().map { n, one in
            Evidence(book: one.0, mentions: one.1.books, vote: votes?[n], about: texts[n], vector: vectors?[n])
        }
    }

    /// What the open services propose about `words`. One that does not answer does not keep the other out.
    /// - Parameter told: hears how far it is.
    func look(about words: [String], on date: Date, told: @escaping @MainActor @Sendable (WindowProgress) -> Void) async throws -> Answer {
        let headings = words.map { $0.lowercased() }.filter(SubjectHeadings.isKnown)
        let catalogue = headings.map(OpenLibrary.core) + OpenLibrary.Order.allCases.map { OpenLibrary.search(about: words, by: $0) }
        let archive = InternetArchive.questions(about: words, on: date)
        let count = Counted(questions: catalogue.count + archive.count, told: told)
        async let books = ask(catalogue, read: OpenLibrary.books) { await count.answered($0) }
        async let scans = ask(archive, read: InternetArchive.books) { await count.answered($0) }
        let (sold, free) = await (books, scans)
        try Task.checkCancellation()
        let evidence = try await vouch(for: sold.found + free.found, headings: headings) { await count.reached($0) }
        return Answer(toBuy: evidence.filter { $0.book.scan == nil }, free: evidence.filter { $0.book.scan != nil }, trouble: sold.trouble ?? free.trouble)
    }

    /// Free scans of the books the library lacks, by the books' ids; `told` hears what is found after every question.
    func freeCopies(of books: [WindowBook], on date: Date, told: @MainActor @Sendable (Double, [String: WindowBook]) -> Void) async -> String? {
        let questions = FreeCopies.questions(about: books, on: date)
        var trouble: String?
        for (n, question) in questions.enumerated() where !Task.isCancelled {
            let answer = await ask([question], read: InternetArchive.books) { _ in }
            trouble = trouble ?? answer.trouble
            await told(Double(n + 1) / Double(questions.count), FreeCopies.copies(of: books, among: answer.found.map(\.book)))
        }
        return trouble
    }

    private func ask(_ addresses: [URL?], read: (Data) throws -> [Candidate], answered: (Int) async -> Void) async -> (found: [Candidate], trouble: String?) {
        var found: [Candidate] = [], trouble: String?
        for address in addresses.compactMap(\.self) where !Task.isCancelled {
            let before = found.count
            do {
                found += try read(await web.data(at: address))
            } catch {
                if error is DecodingError { await web.forget(address) }
                trouble = error.localizedDescription
            }
            await answered(found.count - before)
        }
        return (found, trouble)
    }

    /// Those the library lacks and its books name, or courses assign, with where they are named and what they are like.
    private func vouch(for candidates: [Candidate], headings: [String], reached: (WindowProgress.Step) async -> Void) async throws -> [Evidence] {
        let known = Dictionary(candidates.map { one in
            var filed = one
            filed.filed = headings.filter { SubjectHeadings.isFiled(under: $0, one.subjects, numbers: one.numbers) }
            return (one.book.id, filed)
        }) { first, _ in first }
        guard !known.isEmpty else { return [] }
        await reached(.checking)
        let asked = known.values.sorted { ($0.isCore ? 0 : 1, $0.book.id) < ($1.isCore ? 0 : 1, $1.book.id) }.map(VouchQuestion.init)
        let named = try await EngineQuestion.ask("vouch.py", asked, library: library, as: [Vouched].self)
            .compactMap { vouched in known[vouched.id].map { (candidate: $0, mentions: vouched.books) } }
        await reached(.choosing)
        let texts = named.map(\.candidate.description)
        let votes = try await compare(texts), vectors = votes == nil ? nil : try await embed(texts)
        let filed = named.map(\.candidate).filter { !$0.filed.isEmpty }
        let ofHeading = try await about(filed)
        return named.enumerated().map { n, one in
            Evidence(book: one.candidate.book, mentions: one.mentions, vote: votes?[n], isOfHeading: ofHeading.contains(one.candidate.book.id),
                     about: texts[n], vector: vectors?[n])
        }
    }

    /// Those that are about a heading they are filed under.
    private func about(_ filed: [Candidate]) async throws -> Set<String> {
        guard !filed.isEmpty, let known = try await knownHeadings(), let vectors = try await embed(filed.map(\.description)) else { return [] }
        return Set(zip(filed, vectors).filter { book, vector in
            book.filed.contains { known.isAbout($0, subjects: book.subjects, numbers: book.numbers, vector: vector) }
        }.map(\.0.book.id))
    }
}

/// Counts the answers of questions that are asked side by side.
@MainActor
private final class Counted {
    private var progress: WindowProgress
    private let told: @MainActor @Sendable (WindowProgress) -> Void

    nonisolated init(questions: Int, told: @escaping @MainActor @Sendable (WindowProgress) -> Void) {
        (progress, self.told) = (WindowProgress(questions: questions), told)
    }

    func answered(_ proposed: Int) {
        progress.answered += 1
        progress.proposed += proposed
        told(progress)
    }

    func reached(_ step: WindowProgress.Step) {
        progress.step = step
        told(progress)
    }
}

/// The vectors of the texts compared so far, so that nothing is worked out twice.
actor TextVectors {
    private var kept: [String: [Float]] = [:]

    func of(_ texts: [String], with tools: EmbeddingTools.Found, by embedder: QueryEmbedder) async throws -> [[Float]] {
        let new = Array(Set(texts.filter { kept[$0] == nil })).sorted()
        for (text, vector) in zip(new, try await embedder.embed(all: new, with: tools)) { kept[text] = vector }
        return texts.compactMap { kept[$0] }
    }
}
