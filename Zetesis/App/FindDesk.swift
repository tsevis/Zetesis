import Foundation
import Observation

/// What the person looks for on the internet, and what the catalogues answered. Nothing of it is kept on the disk.
@MainActor @Observable
final class FindDesk {
    /// Open Library and OpenAlex may be asked with the words the person writes here. Off until the person opens it.
    var isOnline = UserDefaults.standard.bool(forKey: FindDesk.onlineKey) {
        didSet {
            UserDefaults.standard.set(isOnline, forKey: Self.onlineKey)
            if isOnline { web.open() } else { goOffline() }
        }
    }
    var text = ""
    var field = WorkQuestion.Field.topic
    /// The question that was answered, or is on its way.
    private(set) var question: WorkQuestion?
    /// Nil until there is one.
    private(set) var answer: WorkFinder.Answer?
    var isLooking: Bool { question != nil && answer == nil }

    @ObservationIgnored private let web = OpenWeb(hosts: OpenWeb.catalogueHosts)
    @ObservationIgnored private var search: Task<Void, Never>?
    /// A work the library's books cite, and by how many.
    typealias Cited = (id: String, work: WindowBook.Work, count: Int)
    @ObservationIgnored private var counted: (state: [Int], own: OwnWorks)?
    @ObservationIgnored private var weighed: (state: [Int], cited: [Cited])?
    private static let onlineKey = "findingAsksTheInternet"

    init() { if isOnline { web.open() } }

    /// Asks both catalogues; a new question takes the place of the one before.
    func look() {
        let asked = WorkQuestion(text, in: field)
        guard isOnline, !asked.isEmpty else { return }
        search?.cancel()
        (question, answer) = (asked, nil)
        let web = web
        search = Task { [weak self] in
            let found = await WorkFinder { try await web.data(at: $0, isKept: false) }.look(for: asked)
            guard !Task.isCancelled else { return }
            self?.answer = found
        }
    }

    func clear() {
        search?.cancel()
        (search, question, answer, counted, weighed) = (nil, nil, nil, nil, nil)
    }

    private func goOffline() {
        web.close()
        clear()
    }

    /// The library's works, worked out once for each state of it.
    func own(for state: [Int], _ make: () -> OwnWorks) -> OwnWorks {
        if let counted, counted.state == state { return counted.own }
        let own = make()
        counted = (state, own)
        return own
    }

    /// The works the library cites and lacks, worked out once for each report.
    func cited(for state: [Int], _ make: () -> [Cited]) -> [Cited] {
        if let weighed, weighed.state == state { return weighed.cited }
        let cited = make()
        weighed = (state, cited)
        return cited
    }
}
