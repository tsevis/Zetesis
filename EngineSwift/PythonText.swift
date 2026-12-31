import Foundation

/// Python's rules on text, where Swift's differ: what is a letter, what is space, how small letters are made. The
/// books' names are matched, and their words indexed, by these rules in both engines.
extension Unicode.Scalar {
    /// White_Space of Unicode, and the four separators that Python counts as space too.
    var isPythonSpace: Bool {
        value < 0x80 ? value == 0x20 || (0x09...0x0D).contains(value) || (0x1C...0x1F).contains(value) : properties.isWhitespace
    }

    /// str.isalnum(): unlike ICU's \w, a combining mark is no part of a word.
    var isPythonAlphanumeric: Bool {
        switch properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: true
        default: properties.numericType != nil
        }
    }

    var isDecimal: Bool { properties.generalCategory == .decimalNumber }
    /// \w
    var isWord: Bool { self == "_" || isPythonAlphanumeric }
    /// [^\W\d_]
    var isWordLetter: Bool { isPythonAlphanumeric && !isDecimal }
}

extension Collection<Unicode.Scalar> {
    /// Every letter taken apart from its accents (NFD), the accents of one letter in no certain order. Foundation takes
    /// a long text apart in a time that grows with the square of its length, so it is given a piece at a time.
    var decomposed: [Unicode.Scalar] {
        var found: [Unicode.Scalar] = [], rest = self[...]
        found.reserveCapacity(count)
        while !rest.isEmpty {
            let piece = rest.prefix(1024)
            found.append(contentsOf: String(String.UnicodeScalarView(piece)).decomposedStringWithCanonicalMapping.unicodeScalars)
            rest = rest[piece.endIndex...]
        }
        return found
    }
}

extension String {
    /// Without the white space at both ends, as str.strip().
    var stripped: String {
        let scalars = unicodeScalars
        guard let first = scalars.firstIndex(where: { !$0.isPythonSpace }),
              let last = scalars.lastIndex(where: { !$0.isPythonSpace }) else { return "" }
        return String(scalars[first...last])
    }

    /// Runs of white space become one space, and none is left at the ends.
    var cleaned: String {
        unicodeScalars.split(whereSeparator: \.isPythonSpace).map { String($0) }.joined(separator: " ")
    }

    /// len(): in code points.
    var codePoints: Int { utf8.reduce(0) { $0 + ($1 & 0xC0 == 0x80 ? 0 : 1) } }

    /// str.lower(). Swift makes every capital sigma "σ"; at the end of a word it is "ς".
    var pythonLowercased: String {
        if utf8.allSatisfy({ $0 < 0x80 }) { return lowercased() }
        let scalars = Array(unicodeScalars)
        // Not a string that grows: each addition would copy all of it, and a book of Markdown is one long page.
        var lower: [Unicode.Scalar] = []
        lower.reserveCapacity(scalars.count)
        for (n, scalar) in scalars.enumerated() {
            if scalar == "Σ" {
                lower.append(Self.isFinal(n, in: scalars) ? "ς" : "σ")
            } else {
                lower.append(contentsOf: scalar.properties.lowercaseMapping.unicodeScalars)
            }
        }
        return lower.string
    }

    /// Final_Sigma of Unicode: after a letter and not before one, whatever marks stand between.
    private static func isFinal(_ n: Int, in scalars: [Unicode.Scalar]) -> Bool {
        let before = scalars[..<n].last { !$0.properties.isCaseIgnorable }, after = scalars[(n + 1)...].first { !$0.properties.isCaseIgnorable }
        return before?.properties.isCased == true && after?.properties.isCased != true
    }

    /// Without accents, as Engine/textfold.py: decomposed, and every combining mark dropped.
    var folded: String {
        if utf8.allSatisfy({ $0 < 0x80 }) { return self }
        var kept = String.UnicodeScalarView()
        for scalar in unicodeScalars.decomposed where scalar.properties.canonicalCombiningClass == .notReordered { kept.append(scalar) }
        return String(kept)
    }

    /// The letters that a regular expression of Python takes for the same when it ignores case, in one form. Only
    /// good for comparing with ASCII words.
    var caseless: String {
        var same = String.UnicodeScalarView()
        for scalar in unicodeScalars {
            switch scalar {
            case "ſ": same.append("s")
            case "\u{212A}": same.append("k")
            case "ı", "İ": same.append("i")
            case "A"..."Z": same.append(Unicode.Scalar(UInt8(scalar.value) + 0x20))
            default: same.append(scalar)
            }
        }
        return String(same)
    }

    /// Runs of three letters or more: the words that say something.
    var longWords: [String] {
        unicodeScalars.split { !$0.isWordLetter }.filter { $0.count >= 3 }.map { String($0) }
    }

    static let pageEnd: UInt8 = 0x0C

    /// The parts between form feeds: split("\f").
    var pages: [String] {
        utf8.split(separator: Self.pageEnd, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }

    /// The lines, each with its end: splitlines(keepends=True), for which more than a new line ends a line.
    var linesWithEnds: [Substring] {
        let scalars = unicodeScalars
        var found: [Substring] = [], start = scalars.startIndex, at = start
        while at < scalars.endIndex {
            let scalar = scalars[at]
            at = scalars.index(after: at)
            guard Self.endsLine(scalar) else { continue }
            if scalar == "\r", at < scalars.endIndex, scalars[at] == "\n" { at = scalars.index(after: at) }
            found.append(self[start..<at])
            start = at
        }
        if start < scalars.endIndex { found.append(self[start...]) }
        return found
    }

    /// The lines without their ends.
    var lines: [String] {
        linesWithEnds.map { line in
            let scalars = line.unicodeScalars
            guard let last = scalars.last, Self.endsLine(last) else { return String(line) }
            return String(scalars.dropLast(last == "\n" && scalars.dropLast().last == "\r" ? 2 : 1))
        }
    }

    private static func endsLine(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0A...0x0D, 0x1C...0x1E, 0x85, 0x2028, 0x2029: true
        default: false
        }
    }

    func begins(with start: String) -> Bool { utf8.starts(with: start.utf8) }
    func ends(with end: String) -> Bool { utf8.reversed().starts(with: end.utf8.reversed()) }
}
