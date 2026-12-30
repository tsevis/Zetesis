import Foundation

/// The papers of one topic as a course: what to read first, what came of it, what is new, and the rest.
struct Course: Equatable, Sendable {
    /// The parts of a course, in the order they are read.
    enum Part: String, Codable, CaseIterable, Identifiable, Sendable {
        case basics, later, today, further
        var id: Self { self }

        /// The parts whose papers count as lessons.
        static let lessons: [Part] = [.basics, .later, .today]
    }

    /// The person's own word on where papers stand, by the items' keys.
    struct Plan: Codable, Equatable, Sendable {
        var parts: [String: Part] = [:]
        /// Papers the person moved among the others of their part, in the order they were given.
        var order: [String] = []
    }

    /// Of fewer papers no course can be made: they are only listed.
    static let least = 6
    private static let mostBasics = 3, mostLater = 4, mostToday = 3
    /// How many of the library's papers must cite one that is among the basics.
    private static let citingBasics = 2
    /// A paper is of today for so many years.
    private static let recent = 4

    /// The first of the years that are of today.
    static func today(in thisYear: Int) -> Int { thisYear - recent + 1 }

    private(set) var papers: [Part: [Int64]] = [:]

    var lessons: [Int64] { Part.lessons.flatMap { papers[$0] ?? [] } }

    func part(of id: Int64) -> Part? { Part.allCases.first { papers[$0]?.contains(id) == true } }

    /// The paper to read now: the one that was begun, or else the first that was not read.
    func next(_ tray: (Int64) -> StudyRecord.Tray?) -> Int64? {
        let open = lessons.filter { tray($0) != .done }
        return open.first { tray($0) == .reading } ?? open.first
    }

    /// `ids` are the topic's papers, each once; `keys` has the keys of all copies of a paper, its own first.
    init(of ids: [Int64], in papers: Papers, plan: Plan, thisYear: Int, year: (Int64) -> Int?, keys: (Int64) -> [String]) {
        let ranked = papers.ranked(ids)
        var parts = ranked.count < Self.least ? [:] : Self.guess(ranked, in: papers, thisYear: thisYear, year: year)
        for id in ranked { if let own = keys(id).lazy.compactMap({ plan.parts[$0] }).first { parts[id] = own } }
        let places = Dictionary(plan.order.enumerated().map { ($1, $0) }) { first, _ in first }
        for part in Part.allCases {
            let here = ranked.filter { (parts[$0] ?? .further) == part }
            // The rest keeps the order of the most cited; the lessons go by year, one without a year last.
            let standing = part == .further ? here : here.enumerated()
                .sorted { (year($0.element) ?? .max, $0.offset) < (year($1.element) ?? .max, $1.offset) }.map(\.element)
            self.papers[part] = Self.arranged(standing) { id in keys(id).lazy.compactMap { places[$0] }.first }
        }
    }

    /// Where each paper stands before the person says anything. Without a year a paper has no place in time.
    private static func guess(_ ranked: [Int64], in papers: Papers, thisYear: Int, year: (Int64) -> Int?) -> [Int64: Part] {
        let dated = ranked.compactMap { id in year(id).map { (id: id, year: $0) } }
        let isRecent = { (year: Int) in year >= today(in: thisYear) }
        let basics = dated.filter { !isRecent($0.year) && papers.weight($0.id) >= citingBasics }.prefix(mostBasics)
        guard let first = basics.map(\.year).min() else { return [:] }
        let later = dated.filter { one in
            !isRecent(one.year) && one.year >= first && papers.weight(one.id) > 0 && !basics.contains { $0.id == one.id }
        }.prefix(mostLater)
        // What nobody could cite yet is judged by how many of the library's papers it cites itself.
        let ties = Dictionary(uniqueKeysWithValues: dated.filter { isRecent($0.year) }.map { ($0.id, papers.before($0.id).count) })
        let today = dated.filter { ties[$0.id, default: 0] > 0 }.sorted { ties[$0.id, default: 0] > ties[$1.id, default: 0] }.prefix(mostToday)
        let all = basics.map { ($0.id, Part.basics) } + later.map { ($0.id, .later) } + today.map { ($0.id, .today) }
        return Dictionary(uniqueKeysWithValues: all)
    }

    /// Those the person arranged take, in their own order, the places they hold among the others.
    private static func arranged(_ ids: [Int64], place: (Int64) -> Int?) -> [Int64] {
        let held = ids.indices.filter { place(ids[$0]) != nil }
        let own = held.map { ids[$0] }.sorted { (place($0) ?? 0) < (place($1) ?? 0) }
        var arranged = ids
        for (at, id) in zip(held, own) { arranged[at] = id }
        return arranged
    }
}

extension Course.Plan {
    /// The paper goes to another part, and nil where the course itself would put it. Copies of it have no say.
    func placing(_ key: String, in part: Course.Part?, copies: [String]) -> Self {
        let gone = Set(copies + [key])
        var next = Self(parts: parts.filter { !gone.contains($0.key) }, order: order.filter { !gone.contains($0) })
        next.parts[key] = part
        return next
    }

    /// The papers of one part stand in this order.
    func arranging(_ keys: [String]) -> Self {
        Self(parts: parts, order: order.filter { !keys.contains($0) } + keys)
    }
}
