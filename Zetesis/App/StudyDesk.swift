import Foundation
import Observation
import os

/// The room of the papers: which there are, which of them are in its list, and in what order.
@MainActor @Observable
final class StudyDesk {
    private(set) var catalog = PaperCatalog.empty { didSet { revision += 1 } }
    /// The engine has looked for papers in this library.
    private(set) var isReady = false
    var record = StudyRecord() { didSet { if (record.kinds, record.corrections, record.plan) != (oldValue.kinds, oldValue.corrections, oldValue.plan) { revision += 1 } } }
    /// Nil until the person goes somewhere.
    var place: PaperList.Place?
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
    @ObservationIgnored private var courses: (books: Int, own: Int, made: [String: Course]) = (-1, -1, [:])
    @ObservationIgnored private var asked: URL?

    func clear() {
        (catalog, isReady, record) = (.empty, false, StudyRecord())
        (place, find, sought, asked) = (nil, "", nil, nil)
    }

    /// The papers, worked out once for each state of the books and of what was decided.
    func papers(books: [Int64: Book], revision booksRevision: Int) -> Papers {
        if let made, made.books == booksRevision, made.own == revision { return made.papers }
        let papers = Papers(catalog: catalog, record: record, books: books)
        made = (booksRevision, revision, papers)
        return papers
    }

    /// A topic's course, worked out once for each state of the books and of what was decided.
    func course(of topic: String, books: Int, _ make: () -> Course) -> Course {
        let own = revision
        if (courses.books, courses.own) != (books, own) { courses = (books, own, [:]) }
        if let made = courses.made[topic] { return made }
        let course = make()
        courses.made[topic] = course
        return course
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
