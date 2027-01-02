import AppKit
import Observation

/// What the window shows: the library's books, the current search and its results.
@MainActor @Observable
final class LibraryModel {
    enum SortOrder: String, CaseIterable, Identifiable {
        case relevance, hits, title, added
        var id: Self { self }

        var label: String {
            switch self {
            case .relevance: String(localized: "Relevance")
            case .hits: String(localized: "Matches")
            case .title: String(localized: "Title")
            case .added: String(localized: "Date added")
            }
        }
    }

    static let recentCount = 200
    static let minimumQueryLength = 2
    static let typingPause: Duration = .milliseconds(120)
    /// A search by meaning reads the whole query, so it waits for a longer pause in the typing.
    static let meaningTypingPause: Duration = .milliseconds(480)
    static let bestPagesPerRow = 2

    private(set) var library: URL?
    private(set) var engine: SearchEngine?
    /// The books of this library were read, even if there are none to show.
    private(set) var hasReadBooks = false
    private(set) var booksByID: [Int64: Book] = [:]
    private(set) var booksByTitle: [Book] = []
    /// Topic changes that the index has not caught up with yet.
    @ObservationIgnored var pendingTopics = PendingTopics()
    /// The last topic change handed to the engine; the next one waits for it.
    @ObservationIgnored var topicWrites: Task<Void, Never>?
    /// The window's, for undoing topic changes.
    @ObservationIgnored weak var undoManager: UndoManager?
    private(set) var topics: [(name: String, count: Int)] = []
    private(set) var lastUpdated: Date?
    private(set) var outcome: SearchOutcome = .empty
    private(set) var isSearching = false
    var errorMessage: String?
    private var averagePages = 1.0
    private var recentIDs: Set<Int64> = []
    /// Who wrote what.
    private(set) var authors = Authors([])
    var declaredTopics: [String] = []
    var dismissedGroups: [Set<String>] = []
    /// Copies the person chose not to keep, as their keys: they leave the shelves and the search.
    private(set) var setAside: Set<String> = []
    /// The books of `setAside`, kept so that they can be brought back.
    private(set) var asideBooks: [Book] = []
    /// The copies whose files Zetesis moved to `_Duplicates`, with what it moved: it brings back these and no other.
    var movedAside: [AsideFolder.Copy] = []
    /// How many of the copies last set aside could not go to `_Duplicates`: those only left the shelves.
    var copiesNotMoved = 0
    /// Groups left as they were, because the copy to keep was not in its place.
    var keptNotFound = 0
    let privacy = PrivateDesk()
    /// The private books while they are locked: they are in nothing that is shown.
    private(set) var lockedBooks: [Book] = []
    /// Books that something was said of and that are nowhere, and the books there were when they were looked for (followMoved).
    @ObservationIgnored var soughtInVain: (lost: Set<String>, present: Set<String>)?
    /// The private books among those that are shown, once the password is given.
    private(set) var privateIDs: Set<Int64> = []
    /// All the private books of this library, shown or not.
    private(set) var secretIDs: Set<Int64> = []
    let copyDesk = CopyDesk()
    /// Which books carry notes.
    let noteDesk = NoteDesk()
    let galaxy = GalaxyDesk()
    let table = TableDesk()
    /// Books sent back from a topic's cart, by topic, as their keys.
    var sentBack: [String: Set<String>] = [:]
    /// The topics whose papers stand on their shelf too (PaperShelves).
    var paperShelves: Set<String> = []
    private var searchTask: Task<Void, Never>?
    private var bestPages: [Int64: [PageHit]] = [:]
    /// Counts the searches shown, so passages fetched for an earlier one are not kept for this one
    /// (the same text searched by words and then by meaning, for instance).
    private(set) var searchGeneration = 0
    private let vectors = VectorStore()
    let embedder = QueryEmbedder()
    /// Counts the openings of an index, so that one that was overtaken installs nothing.
    private var openings = 0
    private var quitObserver: NSObjectProtocol?
    /// llama-server and the model, when search by meaning is switched on in Settings and both are found.
    private(set) var meaningTools: EmbeddingTools.Found?

    /// llama-server and the model are on this Mac, so books can be compared even with search by meaning off.
    private(set) var canCompareBooks = false

    var shelf: Shelf = .library {
        didSet {
            visits = visits.visiting(shelf)
            // The labels go with the shelf, wherever one came to it from.
            if case .topic = shelf, arrangement != .topic { arrangement = .topic }
            if case .language = shelf, arrangement != .language { arrangement = .language }
        }
    }
    private(set) var visits = RoomVisits()
    /// The labels of all the topics are out over the shelves, not only a row of them.
    var showsAllTopics = false {
        didSet { if !showsAllTopics { isFiling = false } }
    }
    /// A book is held to be dropped on a topic: the topics' labels are out even where the books stand by language.
    var isFiling = false
    /// By topic or by language.
    var arrangement = Arrangement(rawValue: UserDefaults.standard.string(forKey: LibraryModel.arrangementKey) ?? "") ?? .topic {
        didSet { UserDefaults.standard.set(arrangement.rawValue, forKey: Self.arrangementKey) }
    }
    var sortOrder: SortOrder = .relevance
    var selectedBookIDs: Set<Int64> = []
    var searchText = "" {
        didSet { if searchText != oldValue { scheduleSearch() } }
    }
    /// The menu called for the search field, which answers by taking the keys, as soon as it is on screen.
    var isSearchCalled = false
    /// The search field looks for pages by meaning rather than by their words.
    var searchesByMeaning = EmbeddingTools.searchesByMeaning {
        didSet {
            EmbeddingTools.searchesByMeaning = searchesByMeaning
            if searchesByMeaning != oldValue { scheduleSearch() }
        }
    }

    let updater = IndexUpdater()
    let desk = TopicDesk()
    /// The shelves that were begun, and the first books for them.
    let starts = StartDesk()
    let covers = CoverDesk()
    let languages = FactDesk(.language)
    /// Where the books were published.
    let countries = FactDesk(.country)
    let globe = GlobeDesk()
    let reportDesk = ReportDesk()
    let guide = GuideDesk()
    /// The papers, apart from the books.
    let study = StudyDesk()
    let shoots = ShootDesk()
    let window = WindowDesk()
    let finding = FindDesk()
    /// Reading aloud.
    let voices = VoiceDesk()
    let catalogue = CatalogueDesk()
    let spotlight = SpotlightDesk()
    /// The page of Settings on screen; nil while the books are.
    var settingsPage: SettingsPage?
    /// A book AnaZetesis asked for, until the books are read.
    @ObservationIgnored var asked: Sibling.Asked?
    /// Works it asked to put on the list of the wanted, until the report is read.
    @ObservationIgnored var wished: [Sibling.Wanted] = []
    /// A reader window to open.
    var reading: ReaderTarget?
    /// Counts the times the books were loaded or changed.
    private(set) var booksRevision = 0
    /// What a search finds is shown on the shelves, instead of as passages.
    var showsShelves = UserDefaults.standard.bool(forKey: LibraryModel.showsShelvesKey) {
        didSet { UserDefaults.standard.set(showsShelves, forKey: Self.showsShelvesKey) }
    }
    /// While nothing is searched, the books are a list instead of standing on the shelves.
    var listsBooks = UserDefaults.standard.bool(forKey: LibraryModel.listsBooksKey) {
        didSet { UserDefaults.standard.set(listsBooks, forKey: Self.listsBooksKey) }
    }

    init() {
        Self.current = self
        updater.onFinish = { [weak self] in
            Task {
                await self?.reopen(force: true)
                self?.askLibrarians()
                if self?.updater.isRunning == false { self?.keepSafetyCopy() }
            }
        }
        privacy.whenLeft { [weak self] in self?.lockPrivate() }
        window.onOwnBooks = { [weak self] in self?.askLibrarians() }
        quitObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [embedder] _ in embedder.stop() }
        Task.detached { QueryEmbedder.stopOrphans() }
        refreshMeaningTools()
        if let saved = LibraryLocation.library { open(saved) } else { guide.begin(library: nil) }
    }

    var canSearchByMeaning: Bool { meaningTools != nil }
    var isSearchingByMeaning: Bool { searchesByMeaning && canSearchByMeaning }

    /// Looks for llama-server and the model again (after Settings changed, or they were installed).
    func refreshMeaningTools() {
        let found = EmbeddingTools.find()
        canCompareBooks = found != nil
        meaningTools = EmbeddingTools.isPrepared ? found : nil
        if !canSearchByMeaning { embedder.stop() }
        if searchesByMeaning { scheduleSearch() }
    }

    var isQuerying: Bool { !outcome.text.isEmpty }
    var libraryIsReachable: Bool { library.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
    /// The book shown in the detail column: only when exactly one is selected.
    var selectedBook: Book? { selectedBookIDs.count == 1 ? selectedBookIDs.first.flatMap { booksByID[$0] } : nil }
    var selectedBooks: [Book] { selectedBookIDs.compactMap { booksByID[$0] } }
    var bookCount: Int { booksByID.count }

    /// Reads all that is kept of the library anew.
    func reload() {
        guard let library else { return }
        self.library = nil
        open(library)
    }

    func open(_ folder: URL) {
        if folder != library {
            hasReadBooks = false
            if library != nil { (asked, wished) = (nil, []) }
            // Nothing of the previous library may linger while the new one has no index yet.
            pendingTopics = PendingTopics()
            outcome = .empty
            desk.clear()
            starts.clear()
            covers.clear()
            languages.clear()
            languages.chosen = ChosenLanguagesStore.load(for: folder)
            countries.clear()
            globe.clear()
            // Another library's authors are not in this one.
            if case .author = place(in: .shelves) { visits = visits.visiting(.all) }
            if case .author = shelf { shelf = .all }
            reportDesk.clear()
            copyDesk.clear()
            galaxy.clear()
            table.clear()
            study.clear()
            shoots.clear()
            shoots.open(folder)
            window.clear()
            finding.clear()
            catalogue.stop()
            window.open(folder)
            noteDesk.open(folder)
            setAside = []
            movedAside = []
            (copiesNotMoved, keptNotFound) = (0, 0)
            undoManager?.removeAllActions(withTarget: self)
            install([])
        }
        library = folder
        LibraryLocation.library = folder
        OpenLibraryLock.hold(folder)
        Task.detached(priority: .utility) { LibraryLocation.noteDrafts.clear() }
        // As the last session left them, before anything of this one changes them.
        keepSafetyCopy()
        declaredTopics = DeclaredTopics.load(for: folder)
        dismissedGroups = DismissedGroups.load(for: folder)
        sentBack = SentBack.load(for: folder)
        paperShelves = PaperShelves.load(for: folder)
        setAside = SetAside.load(for: folder)
        movedAside = MovedAside.load(for: folder)
        study.record = StudyStore.load(for: folder)
        listTopics()
        Task { await reopen(force: true) }
        guard BackgroundAgent.state != .off else { return updater.start(library: folder) }
        // This library is noted for them too. Before our own update: that would find the library taken by the one macOS
        // started, which this ends.
        Task {
            try? await BackgroundAgent.set(true, library: folder)
            if library == folder { updater.start(library: folder) }
        }
    }

    // MARK: - Lists

    /// Matching books in the current shelf, in the chosen order.
    var visibleHits: [BookHit] {
        let hits = outcome.hits.filter { isOnShelf($0.book) }
        switch sortOrder {
        case .relevance: return hits
        case .hits: return hits.sorted { $0.pages > $1.pages }
        case .title: return hits.sorted { $0.book.title.localizedStandardCompare($1.book.title) == .orderedAscending }
        case .added: return hits.sorted { $0.book.added > $1.book.added }
        }
    }

    var visibleTitleMatches: [Book] { outcome.titleMatches.filter(isOnShelf) }

    /// The shelf's books when nothing is searched.
    var shelfBooks: [Book] {
        let place = place(in: .shelves)
        let books = booksByTitle.filter { isOn(isQuerying ? searchedShelf : place, $0) }
        switch sortOrder {
        case .added: return books.sorted { $0.added > $1.added }
        case .hits: return books.sorted { $0.pages > $1.pages }
        case .relevance, .title: return place == .recent ? books.sorted { $0.added > $1.added } : books
        }
    }

    /// Books on a shelf: matching ones while searching, all of them otherwise.
    func count(on shelf: Shelf) -> Int {
        if isQuerying { return outcome.hits.count { isOn(shelf, $0.book) } }
        // Copies are counted as the books they are copies of.
        if case .duplicates = shelf { return twins.groups.count }
        return booksByID.values.count { isOn(shelf, $0) }
    }

    /// How many books each topic's shelf has, or how many of them the search found.
    var countsByTopic: [String: Int] {
        var counts: [String: Int] = [:]
        if isQuerying {
            for hit in outcome.hits { counts[hit.book.topic, default: 0] += 1 }
        } else {
            for book in booksByTitle where isShelved(book) { counts[book.topic, default: 0] += 1 }
        }
        return counts
    }

    func isOnShelf(_ book: Book) -> Bool { isOn(isQuerying ? searchedShelf : shelf, book) }

    func isOn(_ shelf: Shelf, _ book: Book) -> Bool {
        switch shelf {
        case .galaxy, .globe: true
        case .library, .all: isShelved(book)
        case .recent: recentIDs.contains(book.id) && isShelved(book)
        case .unchecked: book.autoTopic
        case .privateBooks: privateIDs.contains(book.id)
        case .duplicates: twins.groupOf[book.id] != nil
        case .suggestions: desk.adviceByBook[book.id].map(stillHolds) ?? false
        case .lacking, .window, .finding, .wanted, .formats: false
        case .study: papers.ids.contains(book.id)
        case .topic(let name): book.topic == name && isShelved(book)
        case .language(let code): languages.code(of: book) == code && isShelved(book)
        case .country(let code): countries.code(of: book) == code && !papers.ids.contains(book.id)
        // Their papers too: everything of theirs that is in the library.
        case .author(let key): authors.wrote(key, book.id)
        }
    }

    var shelfTitle: String {
        switch isQuerying ? searchedShelf : shelf {
        case .library: String(localized: "Library")
        case .all: String(localized: "All Books")
        case .recent: String(localized: "Recent")
        case .unchecked: String(localized: "Sorted Automatically")
        case .privateBooks: String(localized: "Private Collection")
        case .duplicates: String(localized: "Duplicates")
        case .galaxy: table.showsGalaxy ? String(localized: "Galaxy") : String(localized: "Round Table")
        case .suggestions: String(localized: "Sorting")
        case .lacking: String(localized: "Not in the Library")
        case .finding: String(localized: "Find")
        case .wanted: String(localized: "Wanted")
        case .formats: String(localized: "Other Formats")
        case .study: String(localized: "Papers")
        case .window: windowTopic.map(Topic.displayName) ?? String(localized: "Shop Window")
        case .topic(let name): Topic.displayName(name)
        case .language(let code): BookFact.language.name(of: code)
        case .author(let key): authors.name(of: key)
        case .country(let code): BookFact.country.name(of: code)
        case .globe: String(localized: "Globe")
        }
    }

    // MARK: - Search

    private func scheduleSearch() {
        searchTask?.cancel()
        engine?.interruptSearch()
        let text = searchText
        let words = text.split(whereSeparator: \.isWhitespace)
        guard let engine, words.contains(where: { $0.count >= Self.minimumQueryLength }) else {
            outcome = .empty
            isSearching = false
            return
        }
        isSearching = true
        let meaning = isSearchingByMeaning ? meaningTools : nil
        searchTask = Task { [booksByID, averagePages, embedder] in
            try? await Task.sleep(for: Self.typingPause)
            guard !Task.isCancelled else { return }
            do {
                var result = try await engine.search(text, books: booksByID, averagePages: averagePages)
                var meaningError: String?
                if let meaning {
                    // What the words found is there at once, and what is near in meaning joins it.
                    if !(result.hits.isEmpty && result.titleMatches.isEmpty), !Task.isCancelled { found(result, trouble: nil) }
                    try await Task.sleep(for: Self.meaningTypingPause)
                    do {
                        let vector = try await embedder.embed(text, with: meaning)
                        guard !Task.isCancelled else { return }
                        let near = try await engine.searchByMeaning(text, vector: vector, books: booksByID)
                        result = Fusion.blend(words: result, meaning: near)
                    } catch let error where !(error is CancellationError) && !Task.isCancelled {
                        // Meaning failed (llama-server would not start…): the words still found what they found.
                        meaningError = error.localizedDescription
                    }
                }
                guard !Task.isCancelled else { return }
                found(result, trouble: meaningError)
            } catch is CancellationError {
                return
            } catch {
                // URLSession reports a cancelled request as URLError.cancelled, not CancellationError.
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                mendIndex(after: error)
            }
            isSearching = false
        }
    }

    private func found(_ result: SearchOutcome, trouble: String?) {
        bestPages = [:]
        searchGeneration += 1
        // Books may have been locked away while it was searching.
        outcome = result.with(books: booksByID)
        errorMessage = trouble
    }

    /// What the index answers, or nil when it cannot be read. That is then told, and a damaged index mended: no pages is
    /// an answer too, and must not stand for a failure.
    func reading<Answer: Sendable>(_ ask: @MainActor () async throws -> Answer) async -> Answer? {
        do {
            return try await ask()
        } catch {
            guard !(error is CancellationError), !Task.isCancelled else { return nil }
            errorMessage = error.localizedDescription
            mendIndex(after: error)
            return nil
        }
    }

    /// The best passages of a result row, fetched once per search.
    func bestPages(for book: Int64) async -> [PageHit] {
        if let cached = bestPages[book] { return cached }
        guard let engine, isQuerying else { return [] }
        let generation = searchGeneration
        // What was cut short is not kept: the row asks again when it is back in view.
        guard let pages = await reading({ try await pages(of: book, limit: Self.bestPagesPerRow, engine: engine) }) else { return [] }
        if generation == searchGeneration { bestPages[book] = pages }
        return pages
    }

    /// A result's pages: those with the words first (the best `limit`, or with `limit` nil every one in
    /// page order), then the pages nearest in meaning that are not among them. An export names the search it
    /// is of: another may be typed before it ends.
    func pages(of book: Int64, limit: Int?, engine: SearchEngine, in searched: SearchOutcome? = nil) async throws -> [PageHit] {
        let outcome = searched ?? self.outcome
        let cap = limit ?? SearchEngine.bookPageHitLimit
        var found: [PageHit] = []
        if !outcome.query.isEmpty, outcome.hits.contains(where: { $0.book.id == book && $0.matchesWords }) {
            if limit == nil {
                found = try await engine.allPages(book: book, query: outcome.query)
            } else {
                let ranked = outcome.wordPages <= SearchEngine.rankedPassageLimit
                found = try await engine.bestPages(book: book, query: outcome.query, limit: cap, ranked: ranked)
            }
        }
        if found.count < cap, let nearest = outcome.meaningPages?[book] {
            let shown = Set(found.map(\.id))
            found += try await engine.pages(ids: Array(nearest.filter { !shown.contains($0) }.prefix(cap - found.count)))
        }
        return found
    }

    // MARK: - Index

    /// Opens the index for the current library (again, when `force` or when the engine pointed to a new file).
    func reopen(force: Bool) async {
        guard let library else { return }
        openings += 1
        let opening = openings
        guard let url = LibraryLocation.index(for: library) else {
            engine = nil
            // Of the library before this one nothing stays in Spotlight.
            tellSpotlight([], hidden: [])
            return
        }
        if !force, engine?.databaseURL == url { return }
        do {
            let engine = try SearchEngine(databaseURL: url, vectors: vectors)
            let books = try await engine.loadBooks()
            await Self.readNames(of: books)
            let followed = await followPrivate(among: books, in: library)
            guard opening == openings, library == self.library else { return }
            keepFollowed(followed, among: books, in: library)
            self.engine = engine
            hasReadBooks = true
            install(books)
            markPrivate()
            languages.read(books, library: library, database: url)
            countries.read(books, library: library, database: url)
            await reportDesk.load(library: library)
            await study.load(library: library)
            followMoved()
            let updated = await engine.lastUpdated()
            guard opening == openings else { return }
            grantWishes()
            lastUpdated = updated
            let isKnown = DecisionStore.standard.unreadable(for: library).allSatisfy { $0 == .seenBooks }
            errorMessage = privacy.isReadable ? (isKnown ? nil : DecisionStore.trouble)
                : String(localized: "Your private collection could not be read: its books may be on the shelves. Go back to a safety copy, in Settings under Updates.")
            if !searchText.isEmpty { scheduleSearch() }
        } catch {
            guard opening == openings else { return }
            errorMessage = error.localizedDescription
            mendIndex(after: error)
        }
    }

    /// Finds the people of all the books and the words for their backs, which are then kept: the window would stand still for it.
    private nonisolated static func readNames(of books: [Book]) async {
        await Task.detached(priority: .userInitiated) {
            DispatchQueue.concurrentPerform(iterations: books.count) { at in
                _ = Bonds.people(in: books[at].author)
                _ = ShelfLabel.onSpine(books[at].title)
            }
        }.value
    }

    /// Takes the books as the index has them.
    private func install(_ indexed: [Book]) {
        let reloaded = pendingTopics.applied(to: indexed)
        pendingTopics = reloaded.pending
        (asideBooks, lockedBooks) = ([], [])
        show(reloaded.books)
    }

    /// Sets copies aside, or brings them back.
    func leaveAside(_ keys: Set<String>) {
        setAside = keys
        reshelve()
    }

    /// Sorts the same books again into those that are shown and those that are not.
    func reshelve() { show(Array(booksByID.values)) }

    func show(_ shown: [Book]) {
        // Copies that were set aside are kept apart, and come back when they are no longer set aside.
        let all = Dictionary((asideBooks + pendingTopics.shown(on: lockedBooks) + shown).map { ($0.id, $0) }) { _, latest in latest }.values
        asideBooks = all.filter { setAside.contains($0.key) }
        secretIDs = library.map { privacy.collection.ids(among: Array(all), in: Self.id(of: $0)) } ?? []
        let present = all.filter { !setAside.contains($0.key) }, secret = secretIDs.intersection(present.map(\.id))
        privateIDs = privacy.isOpen ? secret : []
        lockedBooks = privacy.isOpen ? [] : present.filter { secret.contains($0.id) }
        let books = privacy.isOpen ? present : present.filter { !secret.contains($0.id) }
        booksByID = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
        booksByTitle = books.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        averagePages = books.isEmpty ? 1 : Double(books.reduce(0) { $0 + $1.pages }) / Double(books.count)
        recentIDs = Set(books.sorted { $0.added > $1.added }.prefix(Self.recentCount).map(\.id))
        authors = Authors(booksByTitle)
        listTopics()
        booksRevision += 1
        let stillThere = selectedBookIDs.filter { booksByID[$0] != nil }
        if stillThere != selectedBookIDs { selectedBookIDs = stillThere }
        outcome = outcome.with(books: booksByID)
        if let library, !books.isEmpty { desk.refresh(library: library, books: booksByID) }
        if hasReadBooks { tellSpotlight(present, hidden: secret) }
        openAsked()
        fileNewcomers()
    }

    func listTopics() {
        topics = TopicList.entries(bookTopics: booksByID.values.map(\.topic), declared: declaredTopics)
    }

    /// What the search found, without the places of the files.
    func exportRecord() async throws -> SearchRecord {
        guard let engine else { throw SQLiteError(message: String(localized: "There is no index yet.")) }
        let outcome = outcome
        return try await SearchRecord.build(outcome: outcome, hits: visibleHits, titleMatches: visibleTitleMatches,
                                            scope: searchScope, library: nil) { book in
            try await self.pages(of: book, limit: MarkdownExport.passagesPerBook, engine: engine, in: outcome)
        }
    }

    /// `keepsFiles` links every book and page to its file on this Mac; without it the file can be given away.
    func exportMarkdown(keepsFiles: Bool) async throws -> String {
        guard let engine, let library else { throw SQLiteError(message: String(localized: "There is no index yet.")) }
        let (outcome, scope) = (outcome, searchScope)
        return try await MarkdownExport.build(outcome: outcome, hits: visibleHits, titleMatches: visibleTitleMatches,
                                              scope: scope, library: keepsFiles ? library : nil,
                                              folders: LibraryFolders.load(for: library)) { book in
            try await self.pages(of: book, limit: MarkdownExport.passagesPerBook, engine: engine, in: outcome)
        }
    }
}
