import Foundation

/// What a person decided in the Study, kept per library by the items' keys.
struct StudyRecord: Codable, Equatable, Sendable {
    /// The trays papers were once sorted into; what lies in the first two is what one keeps for later.
    enum Tray: String, Codable, CaseIterable, Identifiable, Sendable {
        case toRead, reading, done
        var id: Self { self }
    }

    /// Items the person called a paper (true) or a book (false), against what the engine thinks.
    private(set) var kinds: [String: Bool] = [:]
    /// The papers in the trays, by key, the latest first.
    private(set) var trays: [Tray: [String]] = [:]

    /// What the person keeps to read later, the latest first.
    var later: [String] { trays[.toRead, default: []] + trays[.reading, default: []] }

    func calling(_ keys: [String], paper: Bool) -> StudyRecord {
        var next = self
        next.kinds = kinds.merging(keys.map { ($0, paper) }) { $1 }
        return next
    }

    /// Keeps papers for later, or no longer.
    func keeping(_ keys: [String], _ isKept: Bool) -> StudyRecord {
        keys.reversed().reduce(self) { $0.putting($1, in: isKept ? .toRead : nil) }
    }

    /// The paper goes on top of a tray, out of the one it was in; nil takes it out of the trays.
    func putting(_ key: String, in tray: Tray?) -> StudyRecord {
        var next = self
        next.trays = trays.mapValues { $0.filter { $0 != key } }
        if let tray { next.trays[tray] = [key] + next.trays[tray, default: []] }
        return next
    }
}
