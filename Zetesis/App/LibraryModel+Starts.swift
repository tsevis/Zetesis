import Foundation
import os

/// A new shelf: the first books for it, by its name until three of them say what it is about (TopicStart).
extension LibraryModel {
    /// Books on the cart of a new shelf at one time.
    static let firstBooksShown = 10
    private static let booksFoundInside = 60
    private static let startLog = Logger(subsystem: "com.tsevis.zetesis", category: "starts")

    /// What the first books of a topic depend on: when it changes, they are looked for again.
    struct StartCause: Hashable {
        let topic: String, books: Int, refused: Set<String>, words: String, hasLooked: Bool, hasVectors: Bool
    }

    func startCause(of topic: String) -> StartCause {
        StartCause(topic: topic, books: booksRevision, refused: sentBack[topic] ?? [], words: starts.words[topic] ?? "",
                   hasLooked: desk.hasLooked, hasVectors: desk.hasVectors)
    }

    /// The topic has too few books to say what it is about, or was begun a moment ago and is still small.
    func isStarting(_ topic: String) -> Bool {
        let count = count(inTopic: topic)
        return count < TopicStart.enough || (starts.begun.contains(topic) && count < TopicStart.settled)
    }

    /// The topic on the shelves, while it is being begun.
    var startingTopic: String? { cartTopic.flatMap { isStarting($0) ? $0 : nil } }

    func gatherFirstBooks(for topic: String) async {
        guard isStarting(topic) else { return }
        starts.begin(topic)
        // The vectors are still being read: this is asked again as soon as they are there.
        guard desk.hasLooked || booksByID.isEmpty else { return }
        let readings = await readings(of: topic)
        guard !Task.isCancelled else { return }
        let refused = sentBack[topic] ?? [], books = booksByID
        let question = TopicStart.Question(topic: topic, readings: readings,
                                           shelf: books.values.filter { $0.topic == topic }.map(\.id).sorted(),
                                           refused: books.values.filter { refused.contains($0.key) }.map(\.id).sorted())
        let found = await desk.gather(question, books: books)
        guard !Task.isCancelled else { return }
        starts.take(found, for: topic)
    }

    /// The books on the cart of a new shelf. Papers stand in a room of their own, so a shelf that is still empty is not
    /// offered them while there are books, unless the person wants papers on it.
    func firstBooks(for topic: String) -> [Book] { Array(waitingFirst(for: topic).prefix(Self.firstBooksShown)) }

    func hasMoreFirstBooks(for topic: String) -> Bool {
        waitingFirst(for: topic).count > Self.firstBooksShown || starts.passed[topic]?.isEmpty == false
    }

    /// Even with all the books that were found for it, the shelf would not have enough to say what it is about.
    func lacksFirstBooks(for topic: String) -> Bool {
        starts.found[topic] != nil && starts.passed[topic]?.isEmpty != false && count(inTopic: topic) + waitingFirst(for: topic).count < TopicStart.enough
    }

    /// Others come in place of those on the cart.
    func bringOthers(for topic: String) {
        let waiting = waitingFirst(for: topic)
        starts.pass(waiting.prefix(Self.firstBooksShown).map(\.id), of: topic, isLast: waiting.count <= Self.firstBooksShown)
    }

    /// The books whose pages have the words, the likeliest first. Asked from a window of its own: the search of the
    /// shelves behind it stays as it is.
    func booksWithPages(about text: String) async -> [Int64] {
        guard let engine, text.trimmingCharacters(in: .whitespaces).count >= Self.minimumQueryLength else { return [] }
        let books = booksByID, pages = max(Double(books.values.reduce(0) { $0 + $1.pages }) / Double(max(books.count, 1)), 1)
        let found = await reading { try await engine.search(text, books: books, averagePages: pages) }
        return (found?.hits ?? []).prefix(Self.booksFoundInside).map(\.book.id)
    }

    private func waitingFirst(for topic: String) -> [Book] {
        let refused = sentBack[topic] ?? [], passed = starts.passed[topic] ?? []
        let all = (starts.found[topic] ?? []).compactMap { booksByID[$0] }.filter { $0.topic != topic && !refused.contains($0.key) }
        let books = count(inTopic: topic) < TopicStart.enough && !paperShelves.contains(topic) ? all.filter(isShelved) : all
        return (books.count >= TopicStart.enough ? books : all).filter { !passed.contains($0.id) }
    }

    /// The person's words and the topic's name, each with the headings librarians have for it, in whatever language it is.
    private func readings(of topic: String) async -> [TopicStart.Reading] {
        let asked = starts.words[topic] ?? ""
        let names = (asked.isEmpty ? [] : [asked]) + [Topic.displayName(topic)]
        let plain = names.map { TopicStart.Reading(words: [$0]) }
        guard desk.hasVectors, let search = windowSearch else { return plain }
        do {
            let headings = try await search.headings(of: names)
            let groups = names.flatMap { name -> [(words: [String], texts: [String], isHeading: Bool)] in
                let known = headings[name] ?? []
                return [([name], SubjectHeadings.parts(of: name), false)] + (known.isEmpty ? [] : [(known, known, true)])
            }
            guard let vectors = try await search.embed(groups.flatMap(\.texts)) else { return plain }
            var at = 0
            return groups.map { group in
                defer { at += group.texts.count }
                return TopicStart.Reading(words: group.words, vectors: Array(vectors[at..<at + group.texts.count]), isHeading: group.isHeading)
            }
        } catch {
            // Without the model the titles still answer.
            if !(error is CancellationError) { Self.startLog.error("the name of a topic was not understood: \(error.localizedDescription)") }
            return plain
        }
    }
}
