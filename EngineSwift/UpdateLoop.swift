import Foundation
import SQLite3

/// Brings the index up to date with the library's folder, then tells what it is made of (papers, topics, the report) and
/// does the long work: scans, garbled pages, meaning (Engine/update.py). Begins again when books were added meanwhile.
/// One runs at a time for a library, of either engine.
struct UpdateLoop {
    /// Long after the last change, so that a copy in progress is not indexed half-way.
    private static let settle = 90.0
    private static let maxRounds = 5
    private static let patient: Int32 = 10
    /// Recognised books are indexed at most this often, and once more at the end.
    static let indexEvery = 60.0

    typealias Work = (_ shouldStop: @escaping () -> Bool, _ onBook: () throws -> Void) throws -> Void

    let home: EngineHome
    private let journal: Journal, changes: LibraryChanges, care: IndexCare, strain: Strain

    init(home: EngineHome, strain: Strain = .ofMac) {
        (self.home, self.strain) = (home, strain)
        (journal, changes, care) = (Journal(home: home), LibraryChanges(home: home), IndexCare(home: home))
    }

    /// The status to exit with.
    func run(now: Bool, full: Bool, checksIndex: Bool = false) throws -> Int32 {
        try home.supportFolder.makeFolder()
        // The index, the text and the topics hold what the library contains: for its owner only.
        guard chmod(home.supportFolder.text, 0o700) == 0 else { throw FileError(home.supportFolder) }
        try home.dataFolder.makeOwnFolder()
        guard home.library.exists else {
            journal.note("the library is not reachable (disk not connected?)")
            return EXIT_SUCCESS
        }
        var status = EXIT_SUCCESS
        if try !FileLock.unlessHeld(home.updateLock, {
            status = rounds(settle: now ? 0 : Self.settle, full: full, checksIndex: checksIndex)
        }) {
            journal.note("another update is already running")
            say("@busy")
        }
        return status
    }

    /// What to end with after an error: of a full disk, and of a library that is away, the app tells the person in words of their own.
    static func status(after error: any Error) -> Int32 {
        if error is LibraryUnreachable { return LibraryUnreachable.status }
        return DiskFull.isCause(of: error) ? DiskFull.status : EXIT_FAILURE
    }

    /// The cause goes in the journal, and what to end with comes back.
    private func failed(_ what: String, _ error: any Error) -> Int32 {
        journal.note("\(what): \(error.localizedDescription)")
        return Self.status(after: error)
    }

    private func rounds(settle: Double, full: Bool, checksIndex: Bool) -> Int32 {
        var full = full, isMended = false
        do {
            try SafetyCopies(home: home).mendTopics(journal)
            if checksIndex, isIndexDamaged() { full = try mendIndex() || full; isMended = true }
        } catch {
            journal.note("what is damaged could not be mended: \(error.localizedDescription)")
        }
        for _ in 0..<Self.maxRounds {
            guard changes.waitUntilQuiet(settle, journal) else { return EXIT_FAILURE }
            let started = secondsNow()
            do {
                let isNew = try round(full: full)
                full = false
                journal.note(isNew ? "index updated" : "no change")
                say("@done \(isNew ? 1 : 0)")
            } catch let error as LibraryUnreachable {
                return failed("the library is not reachable (disk not connected?)", error)
            } catch let error as DatabaseError where error.isDamaged && !isMended {
                isMended = true
                do { full = try mendIndex() } catch { return failed("the damaged index could not be mended", error) }
                continue
            } catch {
                return failed("the update failed", error)
            }
            if !changes.movedOn(since: started) {
                tellOfLibrary(since: started)
                if care.isDue, !isMended, isIndexDamaged() {
                    isMended = true
                    do { full = try mendIndex() } catch { return failed("the damaged index could not be mended", error) }
                    continue
                }
                do {
                    if try !longWork(since: started) { return EXIT_SUCCESS }
                } catch { return Self.status(after: error) }
            }
            journal.note("files were added during the update, once more")
        }
        return EXIT_SUCCESS
    }

    /// One pass; true if any book was indexed again.
    private func round(full: Bool) throws -> Bool {
        say("@phase inventory")
        let isChanged = try LibraryScan.refresh(home: home, full: full)
        say("@phase text")
        let isRead = try TextReading.run(home: home) > 0
        // Always run: a safety copy may have brought back topics from before a book was moved.
        try TopicTrail(home: home).follow()
        if isRead || isChanged {
            say("@phase classify")
            try TopicGuess(home: home).sortNewBooks()
        }
        // Always run: it is cheap when nothing changed, and it is what picks up topics set by hand.
        say("@phase index")
        let isWritten = try IndexBuild.run(home: home, full: full) > 0
        if home.keepsTopicFolders, isWritten || !home.topicFolder.exists {
            say("@phase topics")
            _ = try TopicFolders(home: home).fill()
        }
        return isWritten
    }

    // MARK: A damaged index

    /// Looks the index through, and keeps a copy of a sound one. What keeps it from looking is not damage.
    private func isIndexDamaged() -> Bool {
        say("@phase checking")
        do {
            return try care.examine() == .damaged
        } catch {
            journal.note("the index could not be checked: \(error.localizedDescription)")
            return false
        }
    }

    /// The kept copy takes its place, and the update brings that up to date. True when there is none, and the index must be made anew.
    private func mendIndex() throws -> Bool {
        let isMended = try care.mend()
        journal.note(isMended ? "the index was damaged: the last sound copy took its place" : "the index was damaged: it is made anew")
        return !isMended
    }

    // MARK: What the library is made of

    /// For the app's Study, its topics and My Library. A failure costs only that.
    private func tellOfLibrary(since: Double) {
        attempt("papers", or: "finding the papers failed") { try Papers(home: home).make() }
        if BookVectors(home: home).isAvailable {
            attempt("books", or: "describing books for topics failed") { try describeBooks(since: since) }
        }
        attempt("report", or: "the report on the library failed") { try LibraryReport(home: home).make() }
    }

    private func attempt(_ phase: String, or failure: String, _ step: () throws -> Bool) {
        say("@phase \(phase)")
        do {
            if try autoreleasepool(invoking: step) { say("@indexed") }
        } catch {
            journal.note("\(failure): \(error.localizedDescription)")
        }
    }

    /// One vector per book, and the older guesses judged again by them.
    private func describeBooks(since: Double) throws -> Bool {
        let described = try BookVectors(home: home).refreshAll { changes.movedOn(since: since) }
        // Judged by half of the books, a guess would not be judged again by all of them.
        let moved = changes.movedOn(since: since) ? 0 : try TopicGuess(home: home).reconsider()
        if moved > 0 {
            _ = try IndexBuild.run(home: home, full: false)
            if home.keepsTopicFolders { _ = try TopicFolders(home: home).fill() }
        }
        return described > 0 || moved > 0
    }

    // MARK: The long work

    /// True if the library changed meanwhile.
    private func longWork(since: Double) throws -> Bool {
        // Hours of work, and the programs that do it, give way to what the person does. Not as background work of macOS
        // (PRIO_DARWIN_BG), which made recognition many times slower (documents/swift-engine.md).
        if getpriority(PRIO_PROCESS, 0) < Self.patient { setpriority(PRIO_PROCESS, 0, Self.patient) }
        do {
            if try recogniseScans(since: since) { return true }
        } catch {
            journal.note("text recognition failed: \(error.localizedDescription)")
            throw error
        }
        guard home.describesPages else { return false }
        say("@phase meaning")
        do {
            while true {
                // It ends for the strain and begins again after it: its server holds the model in memory.
                var isStrained = false
                try PageMeaning(home: home).run {
                    isStrained = strain.isStrained()
                    return isStrained || changes.movedOn(since: since)
                }
                if changes.movedOn(since: since) { return true }
                guard isStrained else { return false }
                if rest(thenPhase: "meaning", since: since) { return true }
            }
        } catch {
            journal.note("search by meaning failed: \(error.localizedDescription)")
            throw error
        }
    }

    /// Waits while the Mac is strained; true when there is something else to do. A topic set meanwhile is such a thing:
    /// it is to be found at once, not after the rest.
    private func rest(thenPhase phase: String, since: Double) -> Bool {
        let topics = home.topics.modified
        func isWanted() -> Bool { home.topics.modified != topics || changes.movedOn(since: since) }
        strain.wait(journal, thenPhase: phase, orUntil: isWanted)
        return isWanted()
    }

    private func recogniseScans(since: Double) throws -> Bool {
        // Asked between books, so with nothing to read there is no rest either.
        var isInterrupted = false
        func isMoved() -> Bool { isInterrupted || changes.movedOn(since: since) }
        func isToStop() -> Bool {
            isInterrupted = isInterrupted || rest(thenPhase: "ocr", since: since)
            return isInterrupted
        }
        return try Self.recogniseScans(
            shouldStop: isMoved,
            scans: { _, onBook in try ScanRecognition(home: home)?.run(shouldStop: isToStop, onBook: onBook) },
            garbled: { _, onBook in try PageMending(home: home)?.run(shouldStop: isToStop, onBook: onBook) },
            index: { _ = try IndexBuild.run(home: home, full: false) })
    }

    /// Scans, then pages whose own text is garbled, until done or the library changes; true if it was interrupted.
    static func recogniseScans(shouldStop: @escaping () -> Bool, scans: Work, garbled: Work, index: @escaping () throws -> Void) throws -> Bool {
        var indexed: ContinuousClock.Instant?, isWaiting = false
        func indexNow() throws {
            isWaiting = false
            try index()
            indexed = .now
            say("@indexed")
        }
        func bookDone() throws {
            // The first book can be found at once; after it, an index pass every so often.
            isWaiting = true
            if indexed.map({ ContinuousClock.now - $0 >= .seconds(indexEvery) }) ?? true { try indexNow() }
        }
        say("@phase ocr")
        // A stop does not wait for an index pass: the next update's picks up what was recognised.
        try scans(shouldStop, bookDone)
        // Garble is judged by the index: a book missing from it would have its own words taken for unknown ones.
        if isWaiting { try indexNow() }
        if !shouldStop() {
            try garbled(shouldStop, bookDone)
            if isWaiting { try indexNow() }
        }
        return shouldStop()
    }
}

/// The disk of the index and the texts has no room left. What was being written is dropped, and nothing else is lost.
enum DiskFull {
    static let status: Int32 = 74

    static func isCause(of error: any Error) -> Bool {
        switch error {
        case let error as FileError: [ENOSPC, EDQUOT].contains(error.code)
        case let error as DatabaseError: error.code & 0xFF == SQLITE_FULL
        default: (error as? CocoaError)?.code == .fileWriteOutOfSpace
        }
    }
}

extension LibraryUnreachable {
    /// What the update answers when the library is not where it was (UNREACHABLE_EXIT in Engine/update.py).
    static let status: Int32 = 75
}
