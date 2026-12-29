import Foundation

/// Who sits round the table with a book: the books it leans on, those that lean on it, those of its author and
/// those that speak of the same things. Nobody sits twice, and of the copies of one book only one comes.
struct Company: Equatable, Sendable {
    enum Side: Int, CaseIterable, Identifiable, Sendable {
        /// Left, right, over the book and under it.
        case leansOn, leansOnIt, author, alike
        var id: Self { self }
    }

    let host: Int64
    let sides: [Side: [Int64]]
    /// How many other copies and editions of the host the library has.
    let copies: Int

    var isEmpty: Bool { sides.values.allSatisfy(\.isEmpty) }
    subscript(side: Side) -> [Int64] { sides[side] ?? [] }

    /// - Parameter alike: the books most like the host, the nearest first.
    static func of(_ host: Int64, among books: [Int64: Book], report: LibraryReport, alike: [Int64]) -> Company {
        let copies = Copies(report.duplicates, books: books)
        let own = copies.all(of: host)
        let fame = Dictionary(report.cited.map { (copies.one(of: $0.book), $0.by.count) }) { $0 + $1 }
        let nearness = Dictionary(alike.enumerated().map { (copies.one(of: $1), $0) }) { first, _ in first }
        // Those nearest to the host sit first; of the others, those the library cites most.
        func order(_ found: some Sequence<Int64>) -> [Int64] {
            Set(found.map(copies.one)).sorted {
                (nearness[$0] ?? .max, -(fame[$0] ?? 0), $0) < (nearness[$1] ?? .max, -(fame[$1] ?? 0), $1)
            }
        }
        var seated = own.union([copies.one(of: host)])
        func seat(_ found: [Int64]) -> [Int64] {
            let new = found.filter { books[$0] != nil && !seated.contains($0) }
            seated.formUnion(new)
            return new
        }
        var sides: [Side: [Int64]] = [:]
        sides[.leansOn] = seat(order(report.cited.filter { !own.isDisjoint(with: $0.by) }.map(\.book)))
        sides[.leansOnIt] = seat(order(report.cited.filter { own.contains($0.book) }.flatMap(\.by)))
        let people = Set(books[host].map { Bonds.people(in: $0.author).map(\.key) } ?? [])
        if !people.isEmpty {
            sides[.author] = seat(order(books.values.filter { !people.isDisjoint(with: Bonds.people(in: $0.author).map(\.key)) }.map(\.id)))
        }
        sides[.alike] = seat(order(alike))
        return Company(host: host, sides: sides, copies: own.count - 1)
    }

    /// The books that citations tie to most others: with them the table is full.
    static func sociable(in report: LibraryReport, books: [Int64: Book], atLeast ties: Int = 4) -> [Int64] {
        var count: [Int64: Int] = [:]
        for entry in report.cited {
            count[entry.book, default: 0] += entry.by.count
            for citing in entry.by { count[citing, default: 0] += 1 }
        }
        return count.filter { $0.value >= ties && books[$0.key] != nil }.sorted { (-$0.value, $0.key) < (-$1.value, $1.key) }.map(\.key)
    }

    /// Which files are one book.
    private struct Copies {
        private let groupOf: [Int64: [Int64]]

        init(_ groups: [LibraryReport.DuplicateGroup], books: [Int64: Book]) {
            let held = groups.map { $0.books.filter { books[$0] != nil } }
            groupOf = Dictionary(held.flatMap { group in group.map { ($0, group) } }) { first, _ in first }
        }

        func all(of book: Int64) -> Set<Int64> { Set(groupOf[book] ?? [book]) }
        func one(of book: Int64) -> Int64 { groupOf[book]?.first ?? book }
    }
}

/// The books that were in the middle of the table, to go back to them and forward again.
struct TableTrail: Equatable, Sendable {
    private var before: [Int64] = [], after: [Int64] = []
    private(set) var host: Int64?

    var hasBefore: Bool { !before.isEmpty }
    var hasAfter: Bool { !after.isEmpty }

    func seating(_ book: Int64) -> TableTrail {
        guard book != host else { return self }
        var trail = self
        if let host { trail.before.append(host) }
        (trail.host, trail.after) = (book, [])
        return trail
    }

    func back() -> TableTrail {
        guard let last = before.last else { return self }
        var trail = self
        trail.before.removeLast()
        if let host { trail.after.append(host) }
        trail.host = last
        return trail
    }

    func forward() -> TableTrail {
        guard let next = after.last else { return self }
        var trail = self
        trail.after.removeLast()
        if let host { trail.before.append(host) }
        trail.host = next
        return trail
    }
}
