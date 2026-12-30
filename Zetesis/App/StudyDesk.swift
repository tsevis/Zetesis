import Foundation
import Observation
import os

/// The room of the papers: which there are, which of them are in its list, and in what order.
@MainActor @Observable
final class StudyDesk {
    /// The papers of the library, what grew from them, and what they rest on and it lacks.
    enum Bench: Hashable {
        case mine, shoots, roots
    }

    private(set) var catalog = PaperCatalog.empty { didSet { revision += 1 } }
    /// The engine has looked for papers in this library.
    private(set) var isReady = false
    var record = StudyRecord() { didSet { if (record.kinds, record.corrections) != (oldValue.kinds, oldValue.corrections) { revision += 1 } } }
    var place = PaperList.Place.all
    /// Where in the room one stands.
    var bench = Bench.mine
    /// The works the library lacks for one topic, and only those the person wants.
    var suggestedTopic: String?
    var showsOnlyWanted = false
    var order = PaperList.Order(rawValue: UserDefaults.standard.string(forKey: StudyDesk.orderKey) ?? "") ?? .essential {
        didSet { UserDefaults.standard.set(order.rawValue, forKey: Self.orderKey) }
    }
    /// What is looked for among the papers.
    var find = ""
    /// The paper the list must be moved to.
    var sought: Int64?
    /// Papers stand only in their own room, not on the shelves with the books.
    var keepsPapersApart = UserDefaults.standard.object(forKey: StudyDesk.apartKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(keepsPapersApart, forKey: Self.apartKey) }
    }

    private static let apartKey = "papersStandApart", orderKey = "papersOrder"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "study")
    /// Counts the changes of what the papers are.
    private(set) var revision = 0
    @ObservationIgnored private var made: (books: Int, own: Int, papers: Papers)?
    @ObservationIgnored private var asked: URL?

    func clear() {
        (catalog, isReady, record) = (.empty, false, StudyRecord())
        (place, find, sought, asked) = (.all, "", nil, nil)
        (bench, suggestedTopic, showsOnlyWanted) = (.mine, nil, false)
    }

    /// The papers, worked out once for each state of the books and of what was decided.
    func papers(books: [Int64: Book], revision booksRevision: Int) -> Papers {
        if let made, made.books == booksRevision, made.own == revision { return made.papers }
        let papers = Papers(catalog: catalog, record: record, books: books)
        made = (booksRevision, revision, papers)
        return papers
    }

    /// Reads what the engine left beside the index, off the main thread.
    func load(library: URL) async {
        asked = library
        guard let url = LibraryLocation.papers(for: library) else { return }
        do {
            let read = try await Task.detached(priority: .utility) {
                try JSONDecoder().decode(PaperCatalog.self, from: Data(contentsOf: url))
            }.value
            guard asked == library else { return }  // another library was opened meanwhile
            (catalog, isReady) = (read, true)
        } catch {
            Self.log.error("the papers could not be read: \(error.localizedDescription, privacy: .public)")
        }
    }
}
