import Foundation

/// Every suggestion of the rack taken at once: which copies stay, and which are set aside for them.
struct SuggestedCopies: Hashable, Sendable {
    /// A group of copies, with what their files told.
    struct Group: Hashable, Sendable {
        let kind: LibraryReport.Kind
        let copies: [CopyChoice.Copy]
    }

    /// One group decided: the copy that stays, and those that go for it.
    struct Decision: Hashable, Sendable {
        let keep: Int64
        let others: [Int64]
    }

    var decisions: [Decision] = []
    var kept: [Int64] { decisions.map(\.keep) }
    var others: [Int64] { decisions.flatMap(\.others) }
    /// How many groups are left for the person to decide on.
    var left = 0

    /// Only the same file and the same edition are taken: two editions are two books, and of a doubtful group only the
    /// person can tell. A group is taken only when all its files were read and one of them is better: a file that was not read may be
    /// the best. Of groups that share a book only the first is taken, so that the copy one keeps does not go with the next.
    static func of(_ groups: [Group]) -> SuggestedCopies {
        var all = SuggestedCopies(), decided: Set<Int64> = []
        for group in groups {
            let ids = group.copies.map(\.id), choice = CopyChoice.make(group.kind, group.copies)
            guard isSure(group), decided.isDisjoint(with: ids), choice.reason != .unread, let keep = choice.keep, hasAll(keep, of: group) else {
                all.left += 1
                continue
            }
            decided.formUnion(ids)
            all.decisions.append(.init(keep: keep, others: ids.filter { $0 != keep }))
        }
        return all
    }

    /// All that has to be known of a group is known, and nothing speaks against it.
    private static func isSure(_ group: Group) -> Bool {
        let facts = group.copies.compactMap(\.facts)
        let hasDamaged = group.copies.contains { $0.formats.contains("pdf") && $0.facts?.make == .unknown }
        guard facts.count == group.copies.count, !hasDamaged else { return false }
        switch group.kind {
        // Of another size they are no longer one file: one was replaced after the library was last read.
        case .file: return Set(facts.map(\.bytes)).count == 1
        case .copy: return true
        case .text, .edition, .contained: return false
        }
    }

    /// The copy to keep has every kind of file that the others have: an EPUB there twice does not send a PDF away.
    private static func hasAll(_ keep: Int64, of group: Group) -> Bool {
        let kept = group.copies.first { $0.id == keep }?.formats ?? []
        return group.copies.allSatisfy { $0.formats.isSubset(of: kept) }
    }
}
