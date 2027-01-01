import Foundation

/// Gives a book the topic a person chose for it when its file was known by another name or in another folder. Only what a
/// person chose: a guess is made again from where the book is now. The topic of the old place stays in topics.json, for a
/// safety copy and for a file that comes back.
struct TopicTrail {
    let home: EngineHome

    /// How many books were given one.
    @discardableResult
    func follow() throws -> Int {
        guard try !home.topics.isMissing() else { return 0 }
        let books = try TextReading.Book.all(home: home).map(\.key), topics = try Topics(home: home)
        let gone = Gone(topics, without: Set(books), home: home)
        guard !gone.isEmpty else { return 0 }
        let found = books.compactMap { key -> (key: ExactText, marks: BookMarks, from: [BookMarks])? in
            guard topics.json[key] == nil || gone.isWaiting, let marks = BookMarks.read(key, home: home) else { return nil }
            let from = gone.match(marks, topics[key])
            return from.isEmpty ? nil : (key, marks, from)
        }
        guard !found.isEmpty else { return 0 }
        let given = try FileLock.holding(home.topicsLock) {
            // Read again: a topic may have been set by hand meanwhile, and that one stays.
            let current = try Topics(home: home)
            let given = found.filter { current.json[$0.key] == topics.json[$0.key] }
            try current.adding(given.compactMap { book in topics[ExactText(book.from[0].key)].map { (book.key, $0.json) } }).save(home: home)
            return given
        }
        for book in given {
            if book.marks.heir != nil { try book.marks.leaving(to: nil).save(home: home) }
            for old in book.from { try old.leaving(to: book.key.string).save(home: home) }
            complain("found again: \(book.from[0].key) is \(book.key.string), and keeps its topic")
        }
        return given.count
    }

    /// The books that a person gave a topic and that are not where they were.
    private struct Gone {
        private let topics: Topics, books: [BookMarks], holding: [FileMark: [Int]]
        var isEmpty: Bool { books.isEmpty }
        /// The topic of one of them was given to no other book yet.
        var isWaiting: Bool { books.contains { $0.heir == nil } }

        init(_ topics: Topics, without present: Set<ExactText>, home: EngineHome) {
            self.topics = topics
            let gone = topics.keys.filter { key in !present.contains(key) && topics[key].map { !$0.isAutomatic } ?? false }
                .compactMap { BookMarks.read($0, home: home) }
            books = gone
            holding = gone.enumerated().reduce(into: [:]) { all, book in for mark in book.element.marks { all[mark, default: []].append(book.offset) } }
        }

        /// The books that this one was, the one whose topic it takes first; none when it keeps what it has. Those it was
        /// before are among them, so that each knows who has its topic now.
        func match(_ marks: BookMarks, _ entry: Topics.Entry?) -> [BookMarks] {
            let alike = Set(marks.marks.flatMap { holding[$0] ?? [] }).sorted().map { books[$0] }.filter(marks.isAlike)
            let from = latest(of: alike, for: marks, entry)
            return from + alike.filter { one in !from.contains { same($0.key, one.key) } && from.contains { same($0.key, one.heir) } }
        }

        private func latest(of alike: [BookMarks], for marks: BookMarks, _ entry: Topics.Entry?) -> [BookMarks] {
            let waiting = alike.filter { $0.heir == nil }
            // It was there, went, and came back: the topic it was given meanwhile is the later one.
            if let entry, !entry.isAutomatic { return waiting.filter { same($0.key, marks.heir) } }
            if !waiting.isEmpty { return agreed(waiting, name: marks.key) }
            guard entry == nil else { return [] }
            // All were followed before, and a safety copy brought back topics from before that: the last of them counts.
            let last = alike.filter { one in !alike.contains { same($0.key, one.heir) } }
            return agreed(last.isEmpty ? alike : last, name: marks.key)
        }

        /// Copies of one file may have been given different topics: then only the name can say which this one was.
        private func agreed(_ books: [BookMarks], name: String) -> [BookMarks] {
            let namesake = books.filter { same(PosixPath($0.key).name, PosixPath(name).name) }
            if namesake.count == 1 { return namesake }
            return Set(books.compactMap { topics[ExactText($0.key)]?.topic }).count == 1 ? books : []
        }

        private func same(_ one: String, _ other: String?) -> Bool { other.map { ExactText(one) == ExactText($0) } ?? false }
    }
}
