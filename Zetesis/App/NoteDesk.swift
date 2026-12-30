import Foundation
import Observation

/// Which books carry notes, counted off the main thread as the books come into view and remembered
/// between launches for as long as a book's file stays the one that was counted.
@MainActor @Observable
final class NoteDesk {
    /// By the book's key, for the books that have notes. One without is not here: the shelves are
    /// drawn again when this changes, and most books have none.
    private(set) var notes: [String: Int] = [:]
    @ObservationIgnored private var tally = NoteTally()
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var waiting: [(key: String, file: URL)] = []
    @ObservationIgnored private var atWork = 0
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var library: URL?
    @ObservationIgnored private var keeping: Task<Void, Never>?
    private static let readersAtOnce = 2
    private static let keepAfter = Duration.seconds(5)

    func open(_ library: URL?) {
        (notes, asked, waiting) = ([:], [], [])
        (atWork, round) = (0, round + 1)
        self.library = library
        tally = library.map(NoteTallies.load(for:)) ?? NoteTally()
    }

    /// Counts the notes of the books that were not asked about yet.
    func read(_ books: [Book], in library: URL) {
        waiting += books.filter { $0.mainPDF != nil && asked.insert($0.key).inserted }.compactMap { book in
            book.mainPDF.map { (book.key, LibraryLocation.url($0, in: library)) }
        }
        while atWork < Self.readersAtOnce, atWork < waiting.count { startReader() }
    }

    /// The file was just written with this many notes in it.
    func noted(_ key: String, file: URL, notes count: Int) {
        asked.insert(key)
        show(key, count)
        guard let stamp = NoteCounter.Stamp(of: file) else { return }
        remember(key, stamp, count)
    }

    /// The books with notes, as far as they were ever counted: `notes` has only those that came into view.
    var counted: Set<String> { Set(tally.entries.filter { $0.value.notes > 0 }.keys) }

    private func startReader() {
        atWork += 1
        Task { [round] in
            while round == self.round, !waiting.isEmpty {
                let (key, file) = waiting.removeFirst()
                let known = tally
                let found = await Task.detached(priority: .utility) { () -> (NoteCounter.Stamp, Int)? in
                    guard let stamp = NoteCounter.Stamp(of: file) else { return nil }
                    if let count = known.notes(of: key, bytes: stamp.bytes, modified: stamp.modified) { return (stamp, count) }
                    return NoteCounter.notes(in: file).map { (stamp, $0) }
                }.value
                guard round == self.round else { return }
                // A file that is not there is asked about again when its books come back into view.
                guard let (stamp, count) = found else { asked.remove(key); continue }
                show(key, count)
                remember(key, stamp, count)
            }
            if round == self.round { atWork -= 1 }
        }
    }

    private func show(_ key: String, _ count: Int) {
        if count > 0 { notes[key] = count } else if notes[key] != nil { notes[key] = nil }
    }

    private func remember(_ key: String, _ stamp: NoteCounter.Stamp, _ count: Int) {
        guard tally.notes(of: key, bytes: stamp.bytes, modified: stamp.modified) != count else { return }
        tally = tally.with(key, bytes: stamp.bytes, modified: stamp.modified, notes: count)
        // Written once the counting rests, not after every book.
        keeping?.cancel()
        keeping = Task { [tally, library] in
            try? await Task.sleep(for: Self.keepAfter)
            guard !Task.isCancelled, let library else { return }
            NoteTallies.save(tally, for: library)
        }
    }
}
