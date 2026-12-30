import Foundation

/// Dated copies of what only the person can give: the topics of the books, and the choices the app keeps. The index can
/// be made again from the books; these cannot.
struct SafetyCopies {
    struct NotFound: LocalizedError { var errorDescription: String? { "there is no such copy" } }

    /// What the app asks for: the copy to go back to, and its choices as they are now, which are kept first.
    struct Return: Codable { let name: String, choices: Data }

    /// One copy, for the app to show.
    struct Listed: Codable, Equatable { let name: String, made: Double, topics: Int }

    private static let topicsFile = "topics.json", choicesFile = "choices.plist"
    private static let allKept = 7, daysKept = 30

    let home: EngineHome
    private var folder: PosixPath { home.safetyFolder / "Choices" }

    // MARK: Keeping

    /// Makes a copy, unless the newest one is the same. Topics that cannot be read are not copied.
    func keep(choices: Data, now: Date = Date()) throws {
        // Without the library's disk its topics are out of reach, and would seem to be none.
        guard home.library.exists else { return }
        try alone {
            let topics = try currentTopics()
            if let topics, Self.count(topics) == nil { return }
            try keep(topics, choices, now)
        }
    }

    /// Nobody writes the topics meanwhile. The lock is not to be taken again inside.
    private func alone<Result>(_ work: () throws -> Result) throws -> Result {
        try home.supportFolder.makeFolder()
        return try FileLock.holding(home.topicsLock, work)
    }

    private func currentTopics() throws -> Data? { try home.topics.isMissing() ? nil : home.topics.contents() }

    private func keep(_ topics: Data?, _ choices: Data, _ now: Date) throws {
        if let newest = try names().last, try same(newest, topics, choices) { return }
        for made in [home.safetyFolder, folder] { try makePrivate(made) }
        // Under another name until it is whole: one cut short is never taken for a copy.
        let making = folder / ".making"
        try? FileManager.default.removeItem(atPath: making.text)
        try makePrivate(making)
        if let topics { try SafeWrite.write(topics, to: making / Self.topicsFile) }
        try SafeWrite.write(choices, to: making / Self.choicesFile)
        let copy = (0...).lazy.map { folder / Self.name(of: now + Double($0)) }.first { !$0.exists }!
        guard rename(making.text, copy.text) == 0 else { throw FileError(copy) }
        for name in Self.superfluous(try names(), now: now) { try FileManager.default.removeItem(atPath: (folder / name).text) }
    }

    private func makePrivate(_ folder: PosixPath) throws {
        try folder.makeOwnFolder()
        guard chmod(folder.text, 0o700) == 0 else { throw FileError(folder) }
    }

    private func same(_ name: String, _ topics: Data?, _ choices: Data) throws -> Bool {
        let copy = folder / name, theirs = copy / Self.topicsFile
        return try (theirs.isMissing() ? nil : theirs.contents()) == topics && (copy / Self.choicesFile).contents() == choices
    }

    /// All of the last week stay, the last of each day for a month, and the last of each month for ever.
    static func superfluous(_ names: [String], now: Date) -> [String] {
        func day(_ back: Int) -> Substring { name(of: now.addingTimeInterval(-Double(back) * 86400)).prefix(8) }
        let week = day(allKept), month = day(daysKept)
        func period(_ name: String) -> Substring { name.prefix(8) >= week ? name[...] : name.prefix(name.prefix(8) >= month ? 8 : 6) }
        let sorted = names.sorted()
        return zip(sorted, sorted.dropFirst()).filter { period($0) == period($1) }.map(\.0)
    }

    // MARK: Going back

    func list() throws -> [Listed] {
        try names().compactMap { name in
            guard let made = Self.date(of: name) else { return nil }
            return Listed(name: name, made: made.timeIntervalSince1970, topics: (try? (folder / name / Self.topicsFile).contents()).flatMap(Self.count) ?? 0)
        }
    }

    /// Puts the topics back as they were in a copy, and returns the choices of that copy. What is there now is kept
    /// first: this too can be taken back.
    func goBack(_ asked: Return) throws -> Data {
        guard try names().contains(asked.name) else { throw NotFound() }
        let copy = folder / asked.name, choices = try (copy / Self.choicesFile).contents()
        let topics = try (copy / Self.topicsFile).isMissing() ? nil : (copy / Self.topicsFile).contents()
        guard home.library.exists else { throw LibraryUnreachable(errorDescription: "the library is not reachable (disk not connected?)") }
        return try alone {
            var now = try currentTopics()
            if let unread = now, Self.count(unread) == nil {
                try setAside()
                now = nil
            }
            try keep(now, asked.choices, Date())
            if let topics { try putBack(topics) }
            return choices
        }
    }

    /// Topics that are lost or cannot be read come back from the newest copy. The unreadable file is set aside.
    func mendTopics(_ journal: Journal) throws {
        try alone {
            let now = try currentTopics()
            if let now, Self.count(now) != nil { return }
            guard let kept = try names().reversed().lazy.compactMap({ try? (folder / $0 / Self.topicsFile).contents() }).first(where: { Self.count($0) != nil })
            else { return }
            if now != nil { try setAside() }
            try putBack(kept)
            journal.note("the topics were lost or damaged: the last copy of them took their place")
        }
    }

    /// It may still be mended by hand.
    private func setAside() throws {
        let aside = PosixPath(home.topics.text + ".damaged-" + Self.name(of: Date()))
        guard rename(home.topics.text, aside.text) == 0 else { throw FileError(aside) }
    }

    private func putBack(_ topics: Data) throws {
        try home.dataFolder.makeOwnFolder()
        try SafeWrite.write(topics, to: home.topics)
    }

    // MARK: Names

    /// Oldest first.
    private func names() throws -> [String] {
        if try folder.isMissing() { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: folder.text).filter { Self.date(of: $0) != nil }.sorted()
    }

    /// How many books have a topic; nil when it is no file of topics.
    private static func count(_ topics: Data) -> Int? { (try? JSONReader.read(topics))?.object?.keys.count }

    private static func name(of date: Date) -> String { clock.string(from: date) }
    private static func date(of name: String) -> Date? { clock.date(from: name) }

    private static var clock: DateFormatter {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = .gmt
        clock.dateFormat = "yyyyMMdd-HHmmss"
        return clock
    }
}
