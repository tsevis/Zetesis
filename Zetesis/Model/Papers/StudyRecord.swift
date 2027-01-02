import Foundation

/// What a person decided about the papers, kept per library by the items' keys.
struct StudyRecord: Codable, Equatable, Sendable {
    /// How far one is with a paper. In none of them it was not read.
    enum Tray: String, Codable, CaseIterable, Identifiable, Sendable {
        case toRead, reading, done
        var id: Self { self }
    }

    /// What a paper's label must say, where its own pages were read badly. An empty part is one that is not known.
    struct Correction: Codable, Hashable, Sendable {
        var title: String, author: String, year: String
    }

    /// What was said to a work that the papers cite and the library lacks.
    enum Answer: String, Codable, Sendable {
        case wanted, no
    }

    /// Items the person called a paper (true) or a book (false), against what the engine thinks.
    private(set) var kinds: [String: Bool] = [:]
    /// The papers in the trays, by key, the latest first.
    private(set) var trays: [Tray: [String]] = [:]
    private(set) var corrections: [String: Correction] = [:]
    /// By the work's id.
    private(set) var answers: [String: Answer] = [:]
    /// What the person changed in the courses.
    private(set) var plan = Course.Plan()
    /// The works the person wants, the latest first.
    private(set) var wants: [Want] = []

    init() {}

    /// What an older version kept has no corrections, no answers, no plan and no wants.
    init(from decoder: any Decoder) throws {
        let kept = try decoder.container(keyedBy: CodingKeys.self)
        kinds = try kept.decodeIfPresent([String: Bool].self, forKey: .kinds) ?? [:]
        trays = try kept.decodeIfPresent([Tray: [String]].self, forKey: .trays) ?? [:]
        corrections = try kept.decodeIfPresent([String: Correction].self, forKey: .corrections) ?? [:]
        answers = try kept.decodeIfPresent([String: Answer].self, forKey: .answers) ?? [:]
        plan = try kept.decodeIfPresent(Course.Plan.self, forKey: .plan) ?? Course.Plan()
        wants = try kept.decodeIfPresent([Readable<Want>].self, forKey: .wants)?.compactMap(\.value) ?? []
    }

    func calling(_ keys: [String], paper: Bool) -> StudyRecord {
        var next = self
        next.kinds = kinds.merging(keys.map { ($0, paper) }) { $1 }
        return next
    }

    /// The paper goes on top of a tray, out of the one it was in; nil takes it out of the trays.
    func putting(_ key: String, in tray: Tray?) -> StudyRecord {
        var next = self
        next.trays = trays.mapValues { $0.filter { $0 != key } }
        if let tray { next.trays[tray] = [key] + next.trays[tray, default: []] }
        return next
    }

    /// The same for a paper the library has more than once: its copies leave the trays.
    func placing(_ key: String, in tray: Tray?, copies: [String]) -> StudyRecord {
        copies.reduce(self) { $0.putting($1, in: nil) }.putting(key, in: tray)
    }

    /// The tray that holds one of these copies of a paper.
    func tray(ofAny copies: [String]) -> Tray? {
        Tray.allCases.first { tray in trays[tray, default: []].contains(where: copies.contains) }
    }

    /// Nil goes back to what the engine read.
    func correcting(_ key: String, _ correction: Correction?) -> StudyRecord {
        var next = self
        next.corrections[key] = correction
        return next
    }

    /// The same for a paper the library has more than once. Copies are told by the `title` they share: when that was
    /// wrong, the others may be other papers, and they stay as they are.
    func correcting(_ key: String, _ correction: Correction?, title: String, copies: [String]) -> StudyRecord {
        let written = corrections[key]
        let alike = copies.filter { correction.map { $0.title == title } ?? (corrections[$0] == written) }
        return alike.reduce(correcting(key, correction)) { $0.correcting($1, correction) }
    }

    func planning(_ plan: Course.Plan) -> StudyRecord {
        var next = self
        next.plan = plan
        return next
    }

    /// The books the person said something of, by key.
    var keys: Set<String> { Set(kinds.keys).union(trays.values.joined()).union(corrections.keys).union(plan.parts.keys).union(plan.order) }

    /// The same, where files went elsewhere.
    func following(_ moves: [String: String]) -> StudyRecord {
        // A paper is in one tray: where its new place is in any, the old one leaves its own.
        var placed = Set(trays.values.joined()), next = self
        // Of copies that are one file now, the one the person came farthest with.
        for tray in Tray.allCases.reversed() {
            guard let keys = trays[tray] else { continue }
            next.trays[tray] = keys.compactMap { key in moves[key].map { placed.insert($0).inserted ? $0 : nil } ?? key }
        }
        (next.kinds, next.corrections) = (kinds.following(moves), corrections.following(moves))
        next.plan = Course.Plan(parts: plan.parts.following(moves), order: plan.order.following(moves))
        return next
    }

    /// Nil takes the answer back.
    func answering(_ work: String, _ answer: Answer?) -> StudyRecord {
        var next = self
        next.answers[work] = answer
        if answer != .wanted { next.wants = wants.filter { $0.id != work } }
        return next
    }
}

extension StudyRecord.Correction {
    /// Without line breaks and spaces that say nothing.
    var tidy: Self {
        let plain = { (text: String) in text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        return Self(title: plain(title), author: plain(author), year: plain(year))
    }

    /// It has a title, and its year is a year or is not known.
    var isFit: Bool { !title.isEmpty && (year.isEmpty || year.wholeMatch(of: /[0-9]{4}/) != nil) }
}

// MARK: - What is wanted

extension StudyRecord {
    /// The work goes on top of the list, once.
    func wanting(_ work: FoundWork, on date: Date = .now) -> StudyRecord {
        guard !wants.contains(where: { $0.work.isExactly(work) }) else { return self }
        var next = self
        next.wants = [Want(work: work, added: date)] + wants
        return next
    }

    /// The work leaves the list, and what was said of it in the papers' room is taken back.
    /// - Parameter marked: the works that can be marked there, where one may stand under several numbers.
    func unwanting(_ work: FoundWork, marked: [FoundWork] = []) -> StudyRecord {
        let gone = Set((wants.map(\.work) + marked).filter { $0.isExactly(work) }.map(\.id) + [work.id])
        var next = self
        next.wants = wants.filter { !gone.contains($0.id) }
        next.answers = answers.filter { !gone.contains($0.key) || $0.value != .wanted }
        return next
    }

    /// The list, and what was marked in the papers' room before there was one.
    func allWants(marked: [FoundWork]) -> [Want] {
        marked.filter { answers[$0.id] == .wanted }.reduce(into: wants) { all, work in
            if !all.contains(where: { $0.work.isExactly(work) }) { all.append(Want(work: work, added: .distantPast)) }
        }
    }

    func noting(_ note: String, on want: String) -> StudyRecord {
        var next = self
        next.wants = wants.map { $0.id == want ? Want(work: $0.work, note: note, added: $0.added) : $0 }
        return next
    }
}
