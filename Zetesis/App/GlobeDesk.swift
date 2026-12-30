import Foundation
import Observation

/// What of the globe is looked at: the countries, or the books of one language or one author on them.
enum GlobeTab: String, CaseIterable, Sendable { case countries, languages, authors }

/// The library as the globe needs it: which books each country published, and who and what is among them.
struct GlobeAtlas: Equatable, Sendable {
    struct Entry: Equatable, Identifiable, Sendable {
        /// A country's or a language's code, or an author's key.
        let id: String
        let name: String
        let books: Set<Int64>
    }

    /// Those with most books first.
    let countries: [Entry], languages: [Entry], authors: [Entry]
    /// How many books have a place on the globe, and how many have none.
    let placed: Int, lost: Int

    static let empty = GlobeAtlas(countries: [], languages: [], authors: [], placed: 0, lost: 0)

    func entries(_ tab: GlobeTab) -> [Entry] {
        switch tab {
        case .countries: countries
        case .languages: languages
        case .authors: authors
        }
    }

    static func sorted(_ entries: [Entry]) -> [Entry] {
        entries.sorted { ($1.books.count, $0.name) < ($0.books.count, $1.name) }
    }
}

/// The room of the globe as it was left.
@MainActor @Observable
final class GlobeDesk {
    struct Stamp: Equatable { let books: Int, countries: Int, languages: Int, papers: Int }

    private(set) var atlas = GlobeAtlas.empty
    @ObservationIgnored private var made: Stamp?
    var tab = GlobeTab.countries { didSet { if tab != oldValue { find = "" } } }
    var camera = GlobeCamera()
    /// The chosen country, and the language or the author whose books alone are shown.
    var country: String?
    var language: String?
    var author: String?
    /// What is looked for among the authors.
    var find = ""
    @ObservationIgnored private var flight: Task<Void, Never>?
    /// Where the globe is turning to by itself.
    private(set) var goal: GlobeCamera?
    private static let steps = 48, step = Duration.milliseconds(16)

    func clear() {
        flight?.cancel()
        (atlas, made, country, language, author, find) = (.empty, nil, nil, nil, nil, "")
    }

    func show(_ atlas: GlobeAtlas, for stamp: Stamp) { (self.atlas, made) = (atlas, stamp) }
    func isMade(for stamp: Stamp) -> Bool { made == stamp }

    /// The books that are shown; nil for all.
    var shown: Set<Int64>? {
        switch tab {
        case .countries: nil
        case .languages: language.flatMap { code in atlas.languages.first { $0.id == code }?.books }
        case .authors: author.flatMap { key in atlas.authors.first { $0.id == key }?.books }
        }
    }

    /// Turns the globe to a place, unless motion is not wanted: then it is there at once.
    func fly(to end: GlobeCamera, isStill: Bool) {
        flight?.cancel()
        goal = nil
        guard !isStill else { return camera = end }
        let start = camera
        goal = end
        flight = Task { [weak self] in
            for n in 1...Self.steps {
                try? await Task.sleep(for: Self.step)
                guard !Task.isCancelled, let self else { return }
                camera = start.going(to: end, done: Double(n) / Double(Self.steps))
            }
            self?.goal = nil
        }
    }

    /// The hand is on the globe: it goes nowhere by itself.
    func hold() {
        flight?.cancel()
        if goal != nil { goal = nil }
    }
}

extension LibraryModel {
    var globeStamp: GlobeDesk.Stamp {
        .init(books: booksRevision, countries: countries.revision, languages: languages.revision, papers: papers.ids.count)
    }

    /// Gathers the books by country, by language and by author. Papers have no publisher's country to speak of.
    func makeAtlas() {
        let stamp = globeStamp
        guard !globe.isMade(for: stamp) else { return }
        let books = booksByTitle.filter { !papers.ids.contains($0.id) }, placed = books.filter { !countries.code(of: $0).isEmpty }
        let ids = Set(placed.map(\.id))
        func entries(_ desk: FactDesk) -> [GlobeAtlas.Entry] {
            Dictionary(grouping: placed, by: desk.code(of:)).map { .init(id: $0.key, name: desk.name(of: $0.key), books: Set($0.value.map(\.id))) }
        }
        let people = authors.everyone.compactMap { key -> GlobeAtlas.Entry? in
            let own = authors.books(by: key).intersection(ids)
            return own.isEmpty ? nil : .init(id: key, name: authors.name(of: key), books: own)
        }
        globe.show(GlobeAtlas(countries: GlobeAtlas.sorted(entries(countries)), languages: GlobeAtlas.sorted(entries(languages)),
                              authors: GlobeAtlas.sorted(people), placed: placed.count, lost: books.count - placed.count), for: stamp)
    }
}
