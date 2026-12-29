import Foundation
import Observation

/// The round table: which book is in the middle, who sits round it, and which books were in the middle before.
@MainActor @Observable
final class TableDesk {
    private(set) var trail = TableTrail()
    /// The table as it is laid; it keeps the book before until the company of the next one is known.
    private(set) var company: Company?
    /// How many times each side gave its places to the next of its books.
    private(set) var turns: [Company.Side: Int] = [:]
    /// The room shows the whole library as a galaxy instead.
    var showsGalaxy = UserDefaults.standard.bool(forKey: TableDesk.galaxyKey) {
        didSet { UserDefaults.standard.set(showsGalaxy, forKey: Self.galaxyKey) }
    }
    private static let galaxyKey = "tableShowsGalaxy"

    func clear() { (trail, company, turns) = (TableTrail(), nil, [:]) }
    func seat(_ book: Int64) { trail = trail.seating(book) }
    func goBack() { trail = trail.back() }
    func goForward() { trail = trail.forward() }

    func lay(_ company: Company) {
        if company.host != self.company?.host { turns = [:] }
        self.company = company
    }

    /// The books of a side that sit now: the first of them, or the next after each turn, and round again.
    func seated(_ side: Company.Side) -> [Int64] {
        guard let books = company?[side], !books.isEmpty else { return [] }
        let rounds = (books.count + RoundTable.seats - 1) / RoundTable.seats
        return Array(books.dropFirst(turns[side, default: 0] % rounds * RoundTable.seats).prefix(RoundTable.seats))
    }

    func turn(_ side: Company.Side) { turns[side, default: 0] += 1 }
}
