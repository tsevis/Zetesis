import Foundation

/// How copies of one book stand: together on an ordinary shelf, and group by group on the rack.
enum DuplicateShelving {
    /// The books in their order, each copy moved up to stand after the first of its group.
    static func together(_ books: [Book], groups: [[Int64]]) -> [Book] {
        let group = Dictionary(groups.enumerated().flatMap { index, ids in ids.map { ($0, index) } }) { first, _ in first }
        var followers: [Int: [Book]] = [:], leader: [Int: Int64] = [:]
        for book in books {
            guard let index = group[book.id] else { continue }
            if leader[index] == nil { leader[index] = book.id } else { followers[index, default: []].append(book) }
        }
        return books.flatMap { book -> [Book] in
            guard let index = group[book.id] else { return [book] }
            return leader[index] == book.id ? [book] + (followers[index] ?? []) : []
        }
    }

    /// Groups laid on decks of one width: a group is never broken, and a deck takes as many as fit.
    static func decks(_ widths: [Double], width: Double, gap: Double) -> [[Int]] {
        var decks: [[Int]] = [], taken = 0.0
        for (index, wide) in widths.enumerated() {
            if let last = decks.indices.last, taken + gap + wide <= width {
                decks[last].append(index)
                taken += gap + wide
            } else {
                decks.append([index])
                taken = wide
            }
        }
        return decks
    }
}
