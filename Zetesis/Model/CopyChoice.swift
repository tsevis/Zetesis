import Foundation

/// Which of the copies of one book to keep, and the one thing that decided it.
struct CopyChoice: Hashable, Sendable {
    /// One copy of a book, with what its file told.
    struct Copy: Hashable, Sendable {
        let id: Int64
        /// Filed under its topic by a person, not by the engine.
        let isFiledByHand: Bool
        /// Nil while the file has not been read, or cannot be.
        let facts: CopyFacts?
        /// The kinds of file the book has, as "pdf" and "md".
        var formats: Set<String> = []
    }

    enum Reason: Hashable, Sendable {
        /// The same file twice, and nothing to choose between them.
        case identical
        /// The same file twice; this one a person filed.
        case filedByHand
        case typeset
        case sharper(dpi: Int, against: Int)
        case colour
        case longer(pages: Int, against: Int)
        /// It holds the other one whole.
        case holds(pages: Int, against: Int)
        case newer(year: Int, against: Int)
        case smaller
        /// The files could not be read, or tell nothing apart.
        case unread
    }

    let keep: Int64?
    let reason: Reason
    /// Every copy is a scan, and none is sharper than another.
    let isEquallySharp: Bool

    /// A scan counts as sharper from this many times the dots of another.
    static let sharper = 1.15
    /// Fewer pages than this share of the longest, and at least `fewPages` fewer, is a shorter copy.
    static let complete = 0.98
    static let fewPages = 3

    static func make(_ kind: LibraryReport.Kind, _ copies: [Copy]) -> CopyChoice {
        let read = copies.compactMap { copy in copy.facts.map { Read(id: copy.id, isFiledByHand: copy.isFiledByHand, facts: $0) } }
        let dots = read.compactMap(\.facts.dpi)
        let isEquallySharp = read.count > 1 && dots.count == read.count
            && Double(dots.max() ?? 0) < Double(dots.min() ?? 0) * sharper
        guard read.count > 1 else {
            return CopyChoice(keep: read.first?.id, reason: .unread, isEquallySharp: false)
        }
        if kind == .file {
            let filed = read.first(where: \.isFiledByHand)
            return CopyChoice(keep: (filed ?? read[0]).id, reason: filed == nil ? .identical : .filedByHand,
                              isEquallySharp: isEquallySharp)
        }
        var left = read, reason: Reason?
        for test in tests(for: kind) where left.count > 1 {
            // A test that no copy passes tells nothing: all of them stay.
            guard let (kept, why) = test(left), !kept.isEmpty, kept.count < left.count else { continue }
            (left, reason) = (kept, reason ?? why)
        }
        return CopyChoice(keep: left[0].id, reason: reason ?? .unread, isEquallySharp: isEquallySharp)
    }
}

// MARK: - The tests, each of which may send some copies away

private struct Read {
    let id: Int64
    let isFiledByHand: Bool
    let facts: CopyFacts
}

private typealias Test = ([Read]) -> (kept: [Read], why: CopyChoice.Reason)?

/// In the order they count. Of editions the newer counts before the longer; a book that holds another
/// is known by its length before anything else.
private func tests(for kind: LibraryReport.Kind) -> [Test] {
    switch kind {
    case .contained: [holding, typeset, sharpest, coloured, newest, smallest]
    case .edition, .text: [typeset, sharpest, coloured, newest, longest, smallest]
    case .file, .copy: [typeset, sharpest, coloured, longest, newest, smallest]
    }
}

private func typeset(_ copies: [Read]) -> ([Read], CopyChoice.Reason)? {
    (copies.filter(\.facts.isTypeset), .typeset)
}

private func sharpest(_ copies: [Read]) -> ([Read], CopyChoice.Reason)? {
    let dots = copies.compactMap(\.facts.dpi)
    guard dots.count == copies.count, let best = dots.max() else { return nil }
    let kept = copies.filter { Double($0.facts.dpi ?? 0) * CopyChoice.sharper > Double(best) }
    guard let other = copies.filter({ copy in !kept.contains { $0.id == copy.id } }).compactMap(\.facts.dpi).max() else { return nil }
    return (kept, .sharper(dpi: best, against: other))
}

private func coloured(_ copies: [Read]) -> ([Read], CopyChoice.Reason)? {
    (copies.filter(\.facts.isColourScan), .colour)
}

private func longer(_ copies: [Read]) -> (kept: [Read], pages: Int, against: Int)? {
    guard let most = copies.map(\.facts.pages).max() else { return nil }
    let kept = copies.filter { copy in
        Double(copy.facts.pages) >= Double(most) * CopyChoice.complete || most - copy.facts.pages < CopyChoice.fewPages
    }
    guard let other = copies.map(\.facts.pages).filter({ pages in !kept.contains { $0.facts.pages == pages } }).max() else { return nil }
    return (kept, most, other)
}

private func longest(_ copies: [Read]) -> ([Read], CopyChoice.Reason)? {
    longer(copies).map { ($0.kept, .longer(pages: $0.pages, against: $0.against)) }
}

private func holding(_ copies: [Read]) -> ([Read], CopyChoice.Reason)? {
    longer(copies).map { ($0.kept, .holds(pages: $0.pages, against: $0.against)) }
}

private func newest(_ copies: [Read]) -> ([Read], CopyChoice.Reason)? {
    let years = copies.compactMap(\.facts.year)
    guard years.count == copies.count, let last = years.max(), let other = years.filter({ $0 < last }).max() else { return nil }
    return (copies.filter { $0.facts.year == last }, .newer(year: last, against: other))
}

private func smallest(_ copies: [Read]) -> ([Read], CopyChoice.Reason)? {
    guard let least = copies.map(\.facts.bytes).min() else { return nil }
    return (copies.filter { $0.facts.bytes == least }, .smaller)
}
