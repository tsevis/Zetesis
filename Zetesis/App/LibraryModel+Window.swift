import Foundation

/// The shop window over the library: what stands in it now.
extension LibraryModel {
    /// The topics that can have a window, with how many missing books each has.
    var windowTopics: [(name: String, count: Int)] {
        topics.filter { !Topic.isUnsorted($0.name) }.map { ($0.name, windowShelves(for: $0.name).toBuy.count) }
    }

    /// What is known of the missing books is ready to be shown.
    var isWindowReady: Bool { window.missing != nil }

    var windowTopic: String? {
        if let chosen = window.topic, topics.contains(where: { $0.name == chosen }) { return chosen }
        let counts = Dictionary(windowTopics.map { ($0.name, $0.count) }) { first, _ in first }
        return WindowPlan.topicOfTheWeek(counts.filter { $0.value > 0 }, on: .now) ?? topics.first?.name
    }

    func windowPlan(for topic: String) -> WindowPlan {
        let shelves = windowShelves(for: topic)
        return WindowPlan(toBuy: shelves.toBuy, scans: shelves.free, seen: window.seen[topic] ?? [], standing: window.standing[topic] ?? [],
                          brought: window.brought.map(\.book))
    }

    /// The free books of a topic that were not downloaded yet, in the cart or waiting for it.
    func freeLeft(for topic: String) -> Int { WindowPlan.left(of: windowShelves(for: topic).free, without: window.brought.map(\.book)).count }

    /// Rings the shop's bell: the assistant brings the next books of the topic.
    func ringForBooks(isStill: Bool) {
        guard let topic = windowTopic else { return }
        let plan = windowPlan(for: topic)
        // While others are on their way, the round does not begin again with those that were seen.
        guard !plan.isAll, plan.hasNext || !window.isLooking else { return }
        window.service.ring(isStill: isStill) { [weak self] in
            guard let self, topic == windowTopic else { return }
            window.turn(topic, from: windowPlan(for: topic), in: library)
        }
    }

    /// The words that are sent when the window asks about a topic.
    func windowWords(for topic: String) -> [String] {
        window.lessons[topic]?.words ?? wordsOfTitles.asking(about: topic, headings: window.headings[topic] ?? [])
    }

    /// The report's missing books, weighed once the books' vectors are read, and again only when the library changes:
    /// who comes back to the window finds it as it was. The books in the window stay there meanwhile: an update in the
    /// background is no reason for them to change under the person's eyes.
    func weighTheWindow() async {
        let state = WindowDesk.Weighed(books: booksRevision, report: reportDesk.reports, hasVectors: desk.hasVectors)
        guard desk.hasLooked, window.weighed != state, let search = windowSearch else { return }
        await window.weigh(reportDesk.report.missing, topics: topics.map(\.name).filter { !Topic.isUnsorted($0) }, as: state, with: search)
    }

    func lookInTheWindow(for topic: String) async {
        guard isWindowReady, let search = windowSearch else { return }
        await window.look(for: topic, asked: windowWords(for: topic), with: search)
    }

    /// The books the report misses, as the shops and the archive know books.
    func seekFreeCopies() async {
        guard let search = windowSearch else { return }
        await window.seekCopies(of: shownReport.missing.map(WindowBook.init), with: search)
    }

    /// Asks for the librarians' numbers of the books that have not been asked about; when they are here, the engine
    /// judges its guesses by them.
    func askLibrarians() {
        guard window.isOnline, window.asksAboutOwnBooks == true else { return catalogue.stop() }
        guard let library, libraryIsReachable, !updater.isRunning, !booksForTheInternet.isEmpty else { return }
        catalogue.ask(about: library, through: window.web, books: { [weak self] in
            self?.library == library ? self?.booksForTheInternet.map(\.key) ?? [] : []
        }, news: { [weak self] in
            if self?.library == library { self?.updater.run(now: true) }
        })
    }

    /// Where the library's books name a book of the window, as the report tells it of its own.
    func citation(of book: WindowBook) -> LibraryReport.MissingBook? {
        if let own = reportDesk.report.missing.first(where: { $0.id == book.id }) { return own }
        guard let mentions = evidence.first(where: { $0.book.id == book.id })?.mentions else { return nil }
        return .init(id: book.id, title: book.title, author: book.author, place: "", publisher: "", year: book.year, count: mentions.count, books: mentions)
    }

    /// Takes a book out of the window, in every entry it has.
    func hideFromWindow(_ book: WindowBook) {
        let same = evidence.map(\.book).filter { $0.id == book.id || $0.isSameWork(as: book) }.map(\.id)
        hideFindings(Set(same + [book.id]))
        window.chosen = nil
    }

    var evidence: [WindowJudge.Evidence] {
        (window.missing ?? []) + window.found.values.flatMap { $0.answer.toBuy + $0.answer.free }
    }

    func windowShelves(for topic: String) -> WindowDesk.Shelves {
        let state = WindowDesk.State(books: booksRevision, report: reportDesk.revision, evidence: window.revision)
        return window.shelves(for: topic, state: state) {
            let judge = WindowJudge(topics: booksByID.mapValues(\.topic), words: wordsOfTitles)
            let hidden = reportDesk.hidden, answer = window.found[topic]?.answer ?? .init()
            let refused = window.refused(in: topic)
            let shown = { (books: [WindowJudge.Evidence]) in judge.chosen(topic, of: books.filter { !hidden.contains($0.book.id) }, without: refused) }
            let free = shown(answer.free)
            // What can be had for free is not sent to the shops.
            let toBuy = shown((window.missing ?? []) + answer.toBuy).filter { one in !free.contains { one.work.isSame(as: $0.work) } }
            return .init(toBuy: toBuy.map(\.book), free: free.map(\.book))
        }
    }

    private var windowSearch: WindowSearch? {
        guard let library else { return nil }
        let books = booksByID, desk = desk, embedder = embedder, vectors = window.vectors
        return WindowSearch(web: window.web, library: library, compare: { texts in
            guard await desk.hasVectors, let tools = EmbeddingTools.find() else { return nil }
            return await desk.votes(on: try await vectors.of(texts, with: tools, by: embedder), books: books)
        }, embed: { texts in
            guard let tools = EmbeddingTools.find() else { return nil }
            return try await vectors.of(texts, with: tools, by: embedder)
        })
    }

    /// Some of them are asked about on the internet.
    private var wordsOfTitles: TopicWords {
        window.words(revision: booksRevision) { booksForTheInternet.filter { booksByID[$0.id] != nil }.sorted { $0.id < $1.id }.map { .init(text: $0.title, topic: $0.topic) } }
    }
}
