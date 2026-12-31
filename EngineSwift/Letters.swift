import Foundation

/// Text as Python has it: a row of code points, cut and counted by them, and equal only when all of them are.
typealias Letters = [Unicode.Scalar]

extension String {
    var letters: Letters { Letters(unicodeScalars) }
}

extension Unicode.Scalar {
    var traits: LetterTable.Traits { LetterTable.shared.traits(of: self) }
}

extension Collection where Element == Unicode.Scalar {
    var string: String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: self)
        return String(view)
    }

    var isASCII: Bool { allSatisfy(\.isASCII) }

    /// lower()
    var lowered: Letters {
        if contains("Σ") || contains("İ") { return string.pythonLowercased.letters }
        let table = LetterTable.shared
        return map(table.lower)
    }

    /// Without accents: decomposed, and every combining mark dropped.
    var folded: Letters { isASCII ? Letters(self) : decomposed.filter { !$0.traits.contains(.combining) } }

    /// What Unicode calls stream-safe: no letter of any language has more accents.
    private static var mostMarks: Int { 30 }

    /// normalize("NFC"), of the first accents of a letter: Foundation puts endless ones in order in a time that grows
    /// with the square of their number.
    var composed: Letters {
        if isASCII { return Letters(self) }
        var marks = 0
        return filter {
            marks = $0.traits.contains(.combining) ? marks + 1 : 0
            return marks <= Self.mostMarks
        }.string.precomposedStringWithCanonicalMapping.letters
    }

    /// isupper()
    var isUpper: Bool {
        var hasCase = false
        for scalar in self {
            let traits = scalar.traits
            if traits.contains(.lower) || traits.contains(.title) { return false }
            if traits.contains(.upper) { hasCase = true }
        }
        return hasCase
    }

    /// islower()
    var isLower: Bool {
        var hasCase = false
        for scalar in self {
            let traits = scalar.traits
            if traits.contains(.upper) || traits.contains(.title) { return false }
            if traits.contains(.lower) { hasCase = true }
        }
        return hasCase
    }

    /// split(), and one space between.
    var spaced: Letters { Letters(split { $0.traits.contains(.space) }.joined(separator: [" "])) }
}

extension BidirectionalCollection where Element == Unicode.Scalar {
    func stripped(_ isDropped: (Unicode.Scalar) -> Bool) -> Letters {
        guard let first = firstIndex(where: { !isDropped($0) }), let last = lastIndex(where: { !isDropped($0) }) else { return [] }
        return Letters(self[first...last])
    }

    /// strip()
    var stripped: Letters { stripped { $0.traits.contains(.space) } }

    /// strip("...")
    func stripped(of marks: String) -> Letters {
        let marks = Set(marks.unicodeScalars)
        return stripped(marks.contains)
    }

    func ends(with marks: String) -> Bool { last.map { marks.unicodeScalars.contains($0) } ?? false }
}

extension Array where Element == Unicode.Scalar {
    /// self[start:end], which Python cuts to what there is.
    func cut(_ start: Int, _ end: Int) -> Letters {
        let from = Swift.min(Swift.max(start, 0), count), to = Swift.min(Swift.max(end, 0), count)
        return from < to ? Letters(self[from..<to]) : []
    }

    func cut(from start: Int) -> Letters { cut(start, count) }

    /// Where the other begins in it, from `start` on (find).
    func firstPlace(of other: Letters, from start: Int = 0) -> Int? {
        guard let first = other.first else { return start <= count ? start : nil }
        return withUnsafeBufferPointer { here in
            other.withUnsafeBufferPointer { wanted in
                var at = start
                while at + wanted.count <= here.count {
                    if here[at] == first {
                        var n = 1
                        while n < wanted.count, here[at + n] == wanted[n] { n += 1 }
                        if n == wanted.count { return at }
                    }
                    at += 1
                }
                return nil
            }
        }
    }

    func holds(_ other: Letters) -> Bool { firstPlace(of: other) != nil }

    /// capitalize()
    var capitalized: Letters {
        guard let first else { return [] }
        // The rest is made small as part of the whole word: a sigma knows what stands before it.
        let small = lowered, ownSmall = [first].lowered.count
        return first.properties.titlecaseMapping.letters + small.dropFirst(ownSmall)
    }

    /// title()
    var titled: Letters {
        var made: Letters = [], start = 0
        func isCased(_ scalar: Unicode.Scalar) -> Bool { !scalar.traits.isDisjoint(with: [.lower, .upper, .title]) }
        while start < count {
            guard isCased(self[start]) else { made.append(self[start]); start += 1; continue }
            var end = start
            while end < count, isCased(self[end]) { end += 1 }
            made += Letters(self[start..<end]).capitalized
            start = end
        }
        return made
    }

    /// casefold()
    var caseFolded: Letters {
        reduce(into: []) { folded, scalar in
            // By how a letter's capital is made small; the few that Unicode folds in another way, by name.
            if scalar == "ı" { folded.append(scalar) } else if scalar == "İ" { folded += "i\u{307}".letters } else {
                folded += scalar.properties.uppercaseMapping.unicodeScalars.flatMap(\.properties.lowercaseMapping.unicodeScalars)
            }
        }
    }
}

extension Array: @retroactive Comparable where Element == Unicode.Scalar {
    /// By code point, as Python sorts.
    public static func < (a: [Unicode.Scalar], b: [Unicode.Scalar]) -> Bool { a.lexicographicallyPrecedes(b) }
}
