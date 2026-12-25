import Foundation
import simd

/// Makes the sky of a library from its books, its report and the vectors of its books.
enum SkyMaker {
    /// The books most like a book that draw it to them.
    static let drawnTo = 6
    /// The lines of meaning shown for a book: its nearest, where they are alike enough.
    static let shownAlike = 2
    static let alikeEnough: Float = 0.62
    /// Pages of a book whose star is as large as stars get.
    static let largeBook: Float = 700
    private static let smallest: Float = 0.18

    /// `topics` are the library's, in the order the sidebar lists them; `matrix` is nil for a library
    /// whose books were never described, and the books then stand by topic and by their other ties.
    static func make(books: [Book], topics: [String], report: LibraryReport, matrix: VectorMatrix?,
                     forces: SkyLayout.Forces = SkyLayout.Forces()) -> Sky {
        let books = books.sorted { $0.id < $1.id }
        guard !books.isEmpty else { return .empty }
        let places = Dictionary(uniqueKeysWithValues: books.enumerated().map { ($1.id, $0) })
        let named = topics + Set(books.map(\.topic)).subtracting(topics).sorted()
        let cloudOf = Dictionary(uniqueKeysWithValues: named.enumerated().map { ($1, $0) })
        let homes = books.map { cloudOf[$0.topic] ?? 0 }
        let near = alike(matrix, places: places, count: books.count)
        let authors = Bonds.byAuthor(books), copies = Bonds.copies(report.duplicates)

        var springs = Set<SkyLayout.Spring>()
        func spring(_ a: Int, _ b: Int, _ pull: Float) { if a != b { springs.insert(.init(a: min(a, b), b: max(a, b), pull: pull)) } }
        for (book, others) in near.enumerated() { for other in others { spring(book, other.row, other.score) } }
        for kin in authors { for (a, b) in zip(kin.books, kin.books.dropFirst()) { spring(places[a] ?? 0, places[b] ?? 0, 0.5) } }
        for tie in copies { if let a = places[tie.from], let b = places[tie.to] { spring(a, b, 2) } }
        let pulls = springs.sorted { ($0.a, $0.b, $0.pull) < ($1.a, $1.b, $1.pull) }
        let at = SkyLayout.place(count: books.count, homes: homes,
                                 springs: pulls, forces: forces)
        let deep = SkyLayout.depths(of: at, springs: pulls)

        var names: [String] = []
        func figures(_ all: [Kin]) -> [Sky.Line] {
            all.flatMap { kin -> [Sky.Line] in
                names.append(kin.name)
                let name = names.count - 1
                return Bonds.figure(kin.books) { places[$0].map { at[$0] } }.compactMap { line($0, places, name: name) }
            }
        }
        var lines: [Bond: [Sky.Line]] = [:]
        lines[.author] = figures(authors)
        lines[.tags] = figures(Bonds.byTag(books))
        lines[.publisher] = figures(Bonds.byPublisher(report.cited))
        lines[.cites] = Bonds.citations(report.cited).compactMap { line($0, places) }
        lines[.sources] = Bonds.sharedSources(report.missing).compactMap { line($0, places) }
        lines[.copies] = copies.compactMap { line($0, places) }
        lines[.meaning] = meaning(near)

        let fame = Dictionary(report.cited.map { ($0.book, $0.by.count) }) { $0 + $1 }
        let stars = books.enumerated().map { n, book in
            Sky.Star(book: book.id, at: at[n], deep: deep[n], cloud: homes[n],
                     size: max(smallest, min(1, (Float(book.pages) / largeBook).squareRoot())), fame: fame[book.id] ?? 0)
        }
        return Sky(stars: stars, clouds: clouds(named, homes: homes, at: at, deep: deep), lines: lines, names: names)
    }

    private static func line(_ tie: Tie, _ places: [Int64: Int], name: Int? = nil) -> Sky.Line? {
        guard let a = places[tie.from], let b = places[tie.to], a != b else { return nil }
        return Sky.Line(a: a, b: b, weight: tie.weight, name: name)
    }

    /// For each book, by its place, the books most like it, by theirs.
    private static func alike(_ matrix: VectorMatrix?, places: [Int64: Int], count: Int) -> [[Nearby.Near]] {
        var near = [[Nearby.Near]](repeating: [], count: count)
        guard let matrix else { return near }
        let place = matrix.ids.map { places[$0] }
        for (row, found) in Nearby.nearest(in: matrix, count: drawnTo).enumerated() {
            guard let book = place[row] else { continue }
            near[book] = found.compactMap { other in place[other.row].map { Nearby.Near(row: $0, score: other.score) } }
        }
        return near
    }

    /// A line from each book to its nearest in meaning, once for a pair that are each other's nearest.
    private static func meaning(_ near: [[Nearby.Near]]) -> [Sky.Line] {
        var seen = Set<SIMD2<Int32>>()
        return near.enumerated().flatMap { book, others in
            others.prefix(shownAlike).filter { $0.score >= alikeEnough }.compactMap { other -> Sky.Line? in
                let pair = SIMD2(Int32(min(book, other.row)), Int32(max(book, other.row)))
                guard seen.insert(pair).inserted else { return nil }
                return Sky.Line(a: Int(pair.x), b: Int(pair.y), weight: Int((other.score * 100).rounded()), name: nil)
            }
        }
    }

    /// Each topic's cloud: about the middle of its books, as wide as most of them reach.
    private static func clouds(_ names: [String], homes: [Int], at: [SIMD2<Float>], deep: [Float]) -> [Sky.Cloud] {
        names.enumerated().map { cloud, name in
            let books = homes.indices.filter { homes[$0] == cloud }
            let own = books.map { at[$0] }
            guard !own.isEmpty else { return Sky.Cloud(name: name, at: .zero, deep: 0, radius: 0, count: 0) }
            let middle = own.reduce(SIMD2<Float>.zero, +) / Float(own.count)
            let spread = (own.reduce(Float(0)) { $0 + simd_distance_squared($1, middle) } / Float(own.count)).squareRoot()
            return Sky.Cloud(name: name, at: middle, deep: books.reduce(Float(0)) { $0 + deep[$1] } / Float(books.count),
                             radius: spread * 1.5, count: own.count)
        }
    }
}
