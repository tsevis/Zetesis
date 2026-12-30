import Foundation

/// Gives newly added books a topic, from the way the library is already organised (Engine/classify_new.py): the topic of
/// the other books in the folder, the folder's name, the books it resembles in meaning or else in words, or its own first
/// subject. Otherwise it stays unsorted. What a person chose is never touched; a guess is judged once more when the rule
/// gets better, or when the librarians' number of the book comes.
struct TopicGuess {
    private static let samplePages = 40, queryWords = 14, neighbours = 15, titleWeight = 3, minFolderBooks = 3
    private static let candidates = 300, commonShare = 0.2
    /// The witnesses together must be so sure of a topic, and the nearest book so close (documents/topics.md).
    private static let sureEnough = 0.7, closeEnough = 0.65
    /// A guess that they are no surer of than this does not stay where it is.
    private static let lost = 0.1
    /// Each is compared with every sorted book; in a larger batch the rest wait for the app's suggestions.
    private static let maxCompared = 500
    private static let word = Pattern(#"[^\W\d_]{4,}"#)

    private struct Book {
        let key: ExactText, title: String
        init(_ json: JSONValue) throws {
            guard let book = json.object, let key = book["key"]?.string, let title = book["title"]?.string else { throw IndexedBook.NotUnderstood() }
            (self.key, self.title) = (ExactText(key), title)
        }
    }

    private typealias Guesses = Ordered<ExactText, JSONObject>

    private let home: EngineHome, journal: Journal, vectors: BookVectors

    init(home: EngineHome) { (self.home, journal, vectors) = (home, Journal(home: home), BookVectors(home: home)) }

    // MARK: New books

    /// Files the books of the inventory that have no entry in topics.json.
    func sortNewBooks() throws {
        guard let list = try JSONReader.read(home.inventory.contents()).array else { throw IndexedBook.NotUnderstood() }
        let found = try home.metadata.isMissing() ? JSONObject() : JSONReader.read(home.metadata.contents()).object ?? JSONObject()
        let added = try guesses(for: list.map(Book.init), Topics(home: home), found)
        guard !added.isEmpty else { return }
        try home.supportFolder.makeFolder()
        try FileLock.holding(home.topicsLock) {
            // Read again: a topic may have been set by hand meanwhile.
            let current = try Topics(home: home)
            let fresh = added.pairs.filter { current.json[$0.0] == nil }.map { ($0.0, $0.1) }
            try Topics(JSONObject()).adding(fresh + current.keys.compactMap { key in current[key].map { (key, $0.json) } }).save(home: home)
        }
        for (key, entry) in added.pairs { complain("new: \(key.string) → \(Self.named(entry["topic"]?.string))") }
    }

    private static func named(_ topic: String?) -> String { topic.flatMap { $0.isEmpty ? nil : $0 } ?? "unsorted" }

    private static func entry(_ topic: ExactText, tags: [String] = []) -> JSONObject {
        JSONObject([("topic", .text(topic)), ("tags", .strings(tags)), ("auto", .bool(true))])
    }

    private func guesses(for books: [Book], _ topics: Topics, _ found: JSONObject) throws -> Guesses {
        var result = fromFolders(books, topics)
        var new = books.filter { topics.json[$0.key] == nil && result[$0.key] == nil }
        // A library sorted by an earlier version keeps its word for unsorted books.
        let isLegacy = topics.keys.contains { topics[$0]?.topic == Topics.legacyUnsorted }
        let unsorted = isLegacy ? Topics.legacyUnsorted : Topics.unsorted
        if !new.isEmpty, vectors.isAvailable {
            for (key, entry) in fromVectors(new, topics.adding(result.pairs.map { ($0.0, $0.1) }), unsorted).pairs { result[key, default: entry] = entry }
            new = new.filter { result[$0.key] == nil }
        }
        if new.isEmpty { return result }
        guard let path = try IndexFile.current(home: home) else {
            for book in new { result[book.key, default: JSONObject()] = Self.fromSubjects(book, found, unsorted) }
            return result
        }
        var words = try WordVote(path)
        for book in new {
            let voted = try words.vote(for: counted(book))
            result[book.key, default: JSONObject()] = voted ?? Self.fromSubjects(book, found, unsorted)
        }
        return result
    }

    private static func fromSubjects(_ book: Book, _ found: JSONObject, _ unsorted: ExactText) -> JSONObject {
        let subjects = found[book.key]?.object?["subjects"]?.strings ?? []
        guard let first = subjects.first else { return entry(unsorted) }
        return entry(ExactText(first), tags: Array(subjects.dropFirst().prefix(3)))
    }

    // MARK: By folder

    /// The first folder a book is in; in a folder added to the library, the first one inside that.
    private func topFolder(_ key: ExactText) -> ExactText? {
        let parts = key.string.utf8.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false).map { ExactText(String(decoding: $0, as: UTF8.self)) }
        if parts.count > 2, home.folders.isAdded(parts[0]) { return parts[1] }
        return parts.count > 1 ? parts[0] : nil
    }

    private func fromFolders(_ books: [Book], _ topics: Topics) -> Guesses {
        // A Calibre library's folders are authors.
        if (home.library / "metadata.db").exists { return Guesses() }
        let sizes = books.compactMap { topFolder($0.key) }.tally
        var votes: [ExactText: Ordered<ExactText, Int>] = [:]
        for book in books {
            if let folder = topFolder(book.key), let entry = topics[book.key], entry.isSorted { votes[folder, default: Ordered()][entry.topic, default: 0] += 1 }
        }
        return books.reduce(into: Guesses()) { guesses, book in
            guard topics.json[book.key] == nil, let folder = topFolder(book.key) else { return }
            let named = folder != "" && sizes[folder, default: 0] >= Self.minFolderBooks ? folder : nil
            if let topic = votes[folder]?.largest?.key ?? named { guesses[book.key, default: JSONObject()] = Self.entry(topic) }
        }
    }

    // MARK: By meaning

    /// Topics for the new books that could be described; none when the sorted books have no vectors yet.
    private func fromVectors(_ new: [Book], _ topics: Topics, _ unsorted: ExactText) -> Guesses {
        let compared = new.prefix(Self.maxCompared), wanted = Set(compared.map(\.key))
        do {
            guard try vectors.all().keys.contains(where: { topics[$0]?.isSorted ?? false }) else { return Guesses() }
            try vectors.refresh(IndexedBook.all(home: home).filter { wanted.contains($0.key) })
            // Its number is asked for after it is in the index; then it is judged once more.
            let known = Witnesses(topics, try vectors.all(), names: try vectors.names(of: topics.names))
            var guesses = Guesses()
            for book in compared where known.vectors[book.key] != nil {
                var entry = Self.entry(Self.surest(Self.sureness(book.key, known)) ?? unsorted)
                entry["rule"] = .number(Witnesses.rule)
                guesses[book.key, default: entry] = entry
            }
            // Those that wait are judged once their turn comes.
            for book in new.dropFirst(Self.maxCompared) { guesses[book.key, default: JSONObject()] = Self.entry(unsorted) }
            return guesses
        } catch {
            journal.note("sorting by meaning failed, sorting by words: \(error.localizedDescription)")
            return Guesses()
        }
    }

    /// How sure the witnesses are of each topic; of none when no book of the library is near enough.
    private static func sureness(_ key: ExactText, _ known: Witnesses) -> Witnesses.Shares {
        let (sure, closeness) = known.hear(key)
        return closeness >= closeEnough ? sure : Witnesses.Shares()
    }

    private static func surest(_ sure: Witnesses.Shares) -> ExactText? { sure.largest.flatMap { $0.value >= sureEnough ? $0.key : nil } }

    // MARK: Again

    /// Judges the older guesses again; how many went to another topic.
    func reconsider() throws -> Int {
        guard try vectors.isAvailable && !home.topics.isMissing() else { return 0 }
        let topics = try Topics(home: home)
        let known = Witnesses(topics, try vectors.all(), names: try vectors.names(of: topics.names), numbers: Catalogue.numbersInUse(home: home))
        let judged = Self.judged(known)
        guard !judged.isEmpty else { return 0 }
        let fresh = try FileLock.holding(home.topicsLock) {
            // Read again: a topic may have been set by hand meanwhile, and that one stays.
            let current = try Topics(home: home), fresh = judged.filter { current.json[$0.0] == topics.json[$0.0] }
            try current.adding(fresh).save(home: home)
            return fresh
        }
        let moved = fresh.filter { ExactText($0.1["topic"]?.string ?? "") != topics[$0.0]?.topic }
        for (key, entry) in moved { complain("moved: \(key.string): \(Self.named(topics[key]?.topic.string)) → \(Self.named(entry["topic"]?.string))") }
        return moved.count
    }

    /// The guesses that no rule as good as this one has judged, judged by it.
    private static func judged(_ known: Witnesses) -> [(ExactText, JSONObject)] {
        let speaking = known.speaking.keys.compactMap { known.topics[$0]?.topic }.tally
        var judged: [(ExactText, JSONObject)] = []
        for key in known.topics.keys {
            guard let entry = known.topics[key], known.vectors[key] != nil, entry.isAutomatic, !Witnesses.isPlaced(key, entry) else { continue }
            let isNumbered = known.numbers[key] != nil, wasNumbered = entry.json["numbered"]?.bool ?? false
            if entry.json["rule"]?.integer == Witnesses.rule, wasNumbered || !isNumbered { continue }
            if judged.count >= maxCompared { break }  // the rest at the next update
            // No other book speaks for the topic of this one, so the witnesses' silence about it says nothing.
            let others = speaking[entry.topic, default: 0] - (known.speaking[key] == nil ? 0 : 1)
            let better = entry.isSorted && others == 0 ? entry.topic : better(entry, sureness(key, known))
            judged.append((key, Self.entry(entry, movedTo: better, isNumbered)))
        }
        return judged
    }

    /// Where a guess belongs: where the witnesses are sure of, or the likeliest when nothing speaks for where it is.
    private static func better(_ entry: Topics.Entry, _ sure: Witnesses.Shares) -> ExactText {
        guard let best = sure.largest else { return entry.topic }
        let isLost = entry.isSorted && sure[entry.topic, default: 0] <= lost
        return best.value >= sureEnough || isLost ? best.key : entry.topic
    }

    /// The guess, judged. The topic it had before it was first moved stays under "was", until it is back there.
    private static func entry(_ before: Topics.Entry, movedTo topic: ExactText, _ isNumbered: Bool) -> JSONObject {
        let first = before.json["was"]?.string.map { ExactText($0) } ?? before.topic
        var entry = before.json
        (entry["was"], entry["numbered"]) = (nil, nil)
        (entry["topic"], entry["rule"]) = (.text(topic), .number(Witnesses.rule))
        if isNumbered { entry["numbered"] = .bool(true) }
        if first != topic { entry["was"] = .text(first) }
        return entry
    }

    // MARK: By words

    /// The words of its title and first pages, as the index holds them.
    private func counted(_ book: Book) throws -> Ordered<Letters, Int> {
        var words = Ordered<Letters, Int>()
        func add(_ text: String, _ weight: Int) {
            let form = text.letters.folded.lowered.map { $0 == "ς" ? "σ" : $0 }
            for word in Self.word.all(in: form) { words[word, default: 0] += weight }
        }
        add(book.title, Self.titleWeight)
        let cache = TextCache(key: book.key, home: home)
        guard cache.text.exists else { return words }
        for row in try cache.readRows(atMost: Self.samplePages) { add(row.object?["text"]?.string ?? "", 1) }
        return words
    }

    /// The most distinctive words of a book become a question to the index, and the best answers vote.
    private struct WordVote {
        private let db: Database, ranking: PageRanking, pages: Double
        /// The number of pages each word is on: the index reads them all to count them, and most books share their words.
        private var known: [Letters: Int64] = [:]

        init(_ path: PosixPath) throws {
            db = try Database(path)
            try db.script("CREATE VIRTUAL TABLE temp.vocab USING fts5vocab(main, pages_fts, row)")
            pages = Double(max(try db.run("SELECT count(*) FROM pages").first?.first?.integer ?? 1, 1))
            ranking = try PageRanking(db)
        }

        private func marks(_ count: Int) -> String { Array(repeating: "?", count: count).joined(separator: ",") }

        private mutating func distinctive(_ words: Ordered<Letters, Int>) throws -> [Letters] {
            let some = words.byValue.prefix(TopicGuess.candidates), new = some.map(\.key).filter { known[$0] == nil }
            if !new.isEmpty {
                for word in new { known[word] = 0 }
                for row in try db.run("SELECT term, doc FROM temp.vocab WHERE term IN (\(marks(new.count)))", new.map { .string($0.string) }) {
                    known[(row[0].string ?? "").letters] = row[1].integer
                }
            }
            return some.compactMap { word, times -> (Double, Letters)? in
                let on = Double(known[word] ?? 0)
                return on > 0 && on < pages * TopicGuess.commonShare ? (Double(times) * log(pages / on), word) : nil
            }.sorted(by: >).prefix(TopicGuess.queryWords).map(\.1)
        }

        /// Nil when no sorted book is like it.
        mutating func vote(for words: Ordered<Letters, Int>) throws -> JSONObject? {
            let terms = try distinctive(words)
            if terms.isEmpty { return nil }
            let query = terms.map { "\"\($0.string)\"" }.joined(separator: " OR ")
            let books = try ranking.books(db, matching: query).prefix(TopicGuess.neighbours)
            let rows = try db.run("SELECT id, topic, tags FROM books WHERE id IN (\(marks(books.count)))", books.map { .integer($0) })
            let info = Dictionary(rows.map { ($0[0].integer ?? 0, $0) }) { $1 }
            var topics = Ordered<ExactText, Double>(), tags = Ordered<Letters, Int>()
            for (rank, book) in books.enumerated() {
                let topic = ExactText(info[book]?[1].string ?? "")
                guard Topics.isTopic(topic) else { continue }
                topics[topic, default: 0] += 1 / Double(rank + 1)
                for tag in (info[book]?[2].string ?? "").letters.split(separator: ",").map(\.stripped) where !tag.isEmpty { tags[tag, default: 0] += 1 }
            }
            return topics.largest.map { TopicGuess.entry($0.key, tags: tags.byValue.prefix(3).map(\.key.string)) }
        }
    }
}
