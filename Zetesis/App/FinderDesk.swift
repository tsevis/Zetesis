import Foundation
import Observation

/// What is looked for and what is chosen in the window of the library (LibraryFinder). It is kept here because that window
/// closes while the person points at a folder, and opens again with what is there.
@MainActor @Observable
final class FinderDesk {
    /// A place on the Mac that the person pointed at.
    struct Spot: Equatable {
        let name: String
        let found: PickedPlaces
    }

    /// The shelf the books are for.
    private(set) var topic: String?
    var text = ""
    /// Whose books are shown; nil for all.
    var place: String?
    /// The books clicked so far, in that order, and the files that are not in the library yet.
    private(set) var books: [Book] = []
    private(set) var files: [URL] = []
    private(set) var spot: Spot?
    private(set) var isLooking = false
    /// It is opened for a folder that was dropped on a shelf, as a window of its own.
    var isAsked = false
    @ObservationIgnored private var look: Task<Void, Never>?

    var count: Int { books.count + files.count }

    func clear() {
        look?.cancel()
        (topic, text, place, books, files, spot, isLooking, look) = (nil, "", nil, [], [], nil, false, nil)
        isAsked = false
    }

    /// What was chosen for a shelf stays until it is put up, or until books are looked for another one.
    func begin(_ topic: String) {
        guard topic != self.topic else { return }
        clear()
        self.topic = topic
    }

    func toggle(_ book: Book) { books = books.contains { $0.id == book.id } ? books.filter { $0.id != book.id } : books + [book] }
    func toggle(_ file: URL) { files = files.contains(file) ? files.filter { $0 != file } : files + [file] }
    func letGo() { (books, files) = ([], []) }
    func leaveSpot() { spot = nil }

    func choose(_ more: [Book]) {
        let known = Set(books.map(\.id))
        books += more.filter { !known.contains($0.id) }
    }

    /// Shows what is in the places the person pointed at; what was pointed at itself is chosen already.
    func look(at picked: [URL], in all: [Book], library: URL, folders: [String: String]) {
        look?.cancel()
        isLooking = true
        let topic = topic
        look = Task {
            let work = Task.detached(priority: .userInitiated) { PickedPlaces.look(at: picked, for: all, library: library, folders: folders) }
            let found = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            (spot, isLooking) = (Spot(name: picked.map(\.lastPathComponent).joined(separator: ", "), found: found), false)
            (text, place) = ("", nil)
            choose(all.filter { found.pointedBooks.contains($0.id) && $0.topic != topic })
            files += found.strangers.filter { found.pointedFiles.contains($0) && !files.contains($0) }
        }
    }
}
