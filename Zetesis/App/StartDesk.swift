import Foundation
import Observation

/// The shelves that were begun while Zetesis is open: the books found for each, what the person asked for in their own
/// words, and the moment a shelf has enough books to say what it is about.
@MainActor @Observable
final class StartDesk {
    /// How long the plate of a shelf that has just got its third book stays lit.
    static let glow: Duration = .seconds(6)

    private(set) var begun: Set<String> = []
    /// The books found for each topic, the likeliest first; nil until they were looked for.
    private(set) var found: [String: [Int64]] = [:]
    /// The books that made room for others.
    private(set) var passed: [String: Set<Int64>] = [:]
    /// What the person wrote to be looked for beside the topic's name.
    var words: [String: String] = [:]
    private(set) var looking: String?
    private(set) var lit: String?
    /// The files that were copied for each topic and are not among its books yet.
    private(set) var coming: [String: Set<String>] = [:]
    /// The window of the library, where books are chosen for a shelf.
    let finder = FinderDesk()

    func clear() {
        (begun, found, passed, words, looking, lit, coming) = ([], [:], [:], [:], nil, nil, [:])
        finder.clear()
    }

    /// `files` are waited for, in place of the names they had before they were copied.
    func expect(_ files: [String], for topic: String, inPlaceOf earlier: [String] = []) {
        coming[topic] = (coming[topic] ?? []).subtracting(earlier).union(files)
    }

    func arrived(_ files: [String], for topic: String) { coming[topic]?.subtract(files) }

    func begin(_ topic: String) {
        begun.insert(topic)
        looking = topic
    }

    func take(_ books: [Int64], for topic: String) {
        found[topic] = books
        stopLooking(for: topic)
    }

    func stopLooking(for topic: String) { if looking == topic { looking = nil } }

    /// Those of `shown` make room for the next ones; after the last the first come again.
    func pass(_ shown: [Int64], of topic: String, isLast: Bool) {
        passed[topic] = isLast ? [] : (passed[topic] ?? []).union(shown)
    }

    /// Other words ask anew: what was passed over may be what they mean.
    func ask(_ text: String, for topic: String) {
        words[topic] = text.trimmingCharacters(in: .whitespacesAndNewlines)
        passed[topic] = []
    }

    func light(_ topic: String) async {
        lit = topic
        try? await Task.sleep(for: Self.glow)
        if lit == topic { lit = nil }
    }
}
