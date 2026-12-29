import Foundation

/// The books that wait for a topic, one at a time: those with a clear one first, a topic after another,
/// then those that could go several ways. A book put off comes round again after the others.
struct SortingDeck {
    let advice: [TopicAdvice]
    private let later: [Int64]

    init(_ advice: [TopicAdvice], later: [Int64] = []) {
        self.later = later
        let counts = Dictionary(grouping: advice.filter(\.isClear)) { $0.choices.first?.topic ?? "" }.mapValues(\.count)
        self.advice = advice.sorted { a, b in
            guard a.isClear == b.isClear else { return a.isClear }
            guard a.isClear else { return a.book < b.book }
            let (first, second) = (a.choices.first?.topic ?? "", b.choices.first?.topic ?? "")
            guard first == second else { return (counts[first] ?? 0, second) > (counts[second] ?? 0, first) }
            return a.book < b.book
        }
    }

    /// The book on the table: the first not put off, else the one put off longest ago.
    var current: TopicAdvice? {
        let waiting = Set(later)
        if let next = advice.first(where: { !waiting.contains($0.book) }) { return next }
        return later.lazy.compactMap { id in advice.first { $0.book == id } }.first
    }

    /// The books that clearly go where the one on the table goes, itself too.
    var alike: [TopicAdvice] {
        guard let current, current.isClear, let topic = current.choices.first?.topic else { return [] }
        return advice.filter { $0.isClear && $0.choices.first?.topic == topic }
    }

    /// The books put off, with this one now the last of them.
    func puttingOff(_ book: Int64) -> [Int64] { later.filter { $0 != book } + [book] }
}
