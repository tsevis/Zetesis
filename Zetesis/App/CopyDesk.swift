import Foundation
import Observation

/// What the files of the copies tell (CopyFacts), read off the main thread as groups of copies come
/// into view. The group that is pointed at is read before the ones that only stand there.
@MainActor @Observable
final class CopyDesk {
    /// By the book's key, which stays when the index is made again.
    private(set) var facts: [String: CopyFacts] = [:]
    /// Files that were asked for and are not there, as when the library's disk is away.
    private(set) var unread: Set<String> = []
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var waiting: [Waiting] = []
    /// Readers at work, and the clearing they were started after.
    @ObservationIgnored private var atWork = 0
    @ObservationIgnored private var round = 0
    /// Files read at a time: a file that does not answer, as one on a disk that sleeps, holds up one
    /// reader and not the others.
    private static let readersAtOnce = 3

    private struct Waiting {
        let key: String
        let pages: Int
        let file: URL?
    }

    func clear() {
        (facts, unread, asked, waiting) = ([:], [], [], [])
        (atWork, round) = (0, round + 1)
    }

    /// What there is to know of a copy is known: its file was read, or it is not there.
    func isSettled(_ book: Book) -> Bool { facts[book.key] != nil || unread.contains(book.key) }

    /// Reads all these files, and looks again for those that were not there.
    func readAll(_ books: [Book], in library: URL) {
        let missing = unread.intersection(books.map(\.key))
        asked.subtract(missing)
        unread.subtract(missing)
        read(books, in: library)
    }

    func read(_ books: [Book], in library: URL, first isFirst: Bool = false) {
        // A file that was not there is looked for again: the disk may be back.
        asked.subtract(unread.intersection(books.map(\.key)))
        let fresh = books.filter { asked.insert($0.key).inserted }.map { book in
            Waiting(key: book.key, pages: book.pages, file: book.mainFile.map { LibraryLocation.url($0, in: library) })
        }
        guard isFirst else {
            waiting += fresh
            while atWork < Self.readersAtOnce, atWork < waiting.count { startReader() }
            return
        }
        // The copies that are pointed at do not wait in the line: the files before them may be slow to answer.
        let keys = Set(books.map(\.key))
        let now = fresh + waiting.filter { keys.contains($0.key) }
        waiting.removeAll { keys.contains($0.key) }
        for copy in now { Task { [round] in await read(copy, round: round) } }
    }

    private func read(_ copy: Waiting, round: Int) async {
        let found = await Task.detached(priority: .utility) {
            copy.file.flatMap { CopyInspector.facts(of: $0, indexedPages: copy.pages) }
        }.value
        // What was read for a library that has been closed since is dropped.
        guard round == self.round else { return }
        if let found {
            facts[copy.key] = found
            unread.remove(copy.key)
        } else {
            unread.insert(copy.key)
        }
    }

    /// Takes files from the front of the line until none waits.
    private func startReader() {
        atWork += 1
        Task { [round] in
            while round == self.round, !waiting.isEmpty { await read(waiting.removeFirst(), round: round) }
            if round == self.round { atWork -= 1 }
        }
    }
}
