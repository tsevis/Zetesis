import Foundation

/// Files that are copied into the library for a topic. The engine reads them first, and may think of another topic for them;
/// when they stand among the books they go to the one the person chose.
extension LibraryModel {
    private static let waitingKey = "newcomersToTopics"

    /// The topic each copied file waits to go to, by its path in the library. Kept, for the app may quit before they are read.
    private func waiting(in library: URL) -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: Self.waitingKey)?[library.path(percentEncoded: false)] as? [String: String]) ?? [:]
    }

    private func keepWaiting(_ files: [String: String], in library: URL) {
        let others = (UserDefaults.standard.dictionary(forKey: Self.waitingKey) ?? [:]).filter { $0.key != library.path(percentEncoded: false) }
        UserDefaults.standard.set(files.isEmpty ? others : others.merging([library.path(percentEncoded: false): files]) { $1 }, forKey: Self.waitingKey)
    }

    func bringIn(_ files: [URL], for topic: String) {
        guard let library, !files.isEmpty else { return }
        let originals = files.map(\.path)
        starts.expect(originals, for: topic)
        // Whether they are papers is known once they are read: the person chose them for this shelf, whatever they are. The
        // shelf of an older topic stays as it was arranged.
        if isStarting(topic) { welcomePapers(on: topic) }
        Task {
            do {
                let here = try await Task.detached(priority: .userInitiated) { try NewcomerShelf.copy(files, for: topic, into: library) }.value
                let paths = here.map { $0.pathComponents.suffix(2).joined(separator: "/") }
                keepWaiting(waiting(in: library).merging(paths.map { ($0, topic) }) { $1 }, in: library)
                guard self.library == library else { return }
                starts.expect(paths, for: topic, inPlaceOf: originals)
                fileNewcomers()
            } catch {
                guard self.library == library else { return }
                starts.expect([], for: topic, inPlaceOf: originals)
                errorMessage = error.localizedDescription
            }
        }
    }

    /// The topic whose shelf is shown, where files can be dropped.
    var topicForFiles: String? {
        guard !isQuerying, case .topic(let topic) = place(in: .shelves), !Topic.isUnsorted(topic) else { return nil }
        return topic
    }

    /// Books of the library under a topic, to be undone together; papers stand on a new shelf with the rest.
    func file(_ books: [Book], on topic: String) {
        guard !books.isEmpty else { return }
        if isStarting(topic), books.contains(where: { papers.ids.contains($0.id) }) { welcomePapers(on: topic) }
        setTopic(topic, for: books)
    }

    /// Files dropped on a topic's shelf go there at once: those the library has are filed, the others are copied into it.
    /// What is in a folder is shown first, for the person to choose.
    func takeIn(_ dropped: [URL], for topic: String) -> Bool {
        let files = dropped.filter(\.isFileURL)
        guard let library, !files.isEmpty else { return false }
        let hasFolder = files.contains { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
        if hasFolder {
            starts.finder.begin(topic)
            lookInside(files)
            starts.finder.isAsked = true
            return true
        }
        let books = booksByTitle, folders = LibraryFolders.load(for: library)
        Task {
            let found = await Task.detached(priority: .userInitiated) { PickedPlaces.look(at: files, for: books, library: library, folders: folders) }.value
            guard self.library == library else { return }
            if found.books.isEmpty, found.strangers.isEmpty {
                errorMessage = String(localized: "There is nothing here that Zetesis can put on this shelf. It reads PDF, EPUB, DjVu, Word, RTF, OpenDocument and plain text.")
            }
            file(found.books.compactMap { booksByID[$0] }.filter { $0.topic != topic || $0.autoTopic }, on: topic)
            bringIn(found.strangers, for: topic)
        }
        return true
    }

    /// Shows in the window of the library what is in these places.
    func lookInside(_ places: [URL]) {
        guard let library else { return }
        starts.finder.look(at: places, in: booksByTitle, library: library, folders: LibraryFolders.load(for: library))
    }

    /// Those that were read since go to their topics. One whose file or topic is gone is waited for no more; where the whole
    /// library is away, as with a disk that is not plugged in, all wait on.
    func fileNewcomers() {
        guard let library else { return }
        let waiting = waiting(in: library)
        guard !waiting.isEmpty, FileManager.default.fileExists(atPath: library.path) else { return }
        let places = Dictionary(booksByTitle.flatMap { book in book.files.map { ($0, book) } }) { first, _ in first }
        let names = Set(topics.map(\.name))
        let here = waiting.filter { places[$0.key] != nil }
        let left = waiting.filter { places[$0.key] == nil && names.contains($0.value) && FileManager.default.fileExists(atPath: library.appending(path: $0.key).path) }
        guard left.count != waiting.count else { return }
        // Before they are moved: a move shows the books again.
        keepWaiting(left, in: library)
        for (topic, files) in Dictionary(grouping: here, by: \.value) {
            starts.arrived(files.map(\.key), for: topic)
            guard names.contains(topic) else { continue }
            setTopic(topic, for: files.compactMap { places[$0.key] }.filter { $0.topic != topic || $0.autoTopic })
        }
    }
}
