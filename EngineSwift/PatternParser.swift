/// A regular expression of Python taken apart: as much of the language as the engine's patterns use.
indirect enum PatternPart {
    case letter(LetterSet)
    case sequence([PatternPart])
    case choice([PatternPart])
    case group(Int, PatternPart)
    case repeated(PatternPart, least: Int, most: Int, isLazy: Bool)
    case look(PatternPart, isAhead: Bool, isNegated: Bool)
    case start(everyLine: Bool), end(everyLine: Bool)
    case edge(isNegated: Bool)

    /// How many characters it takes, when that is always the same.
    var width: Int? {
        switch self {
        case .letter: return 1
        case .sequence(let parts):
            let widths = parts.compactMap(\.width)
            return widths.count == parts.count ? widths.reduce(0, +) : nil
        case .choice(let parts):
            let widths = Set(parts.map(\.width))
            return widths.count == 1 ? widths.first ?? nil : nil
        case .group(_, let part): return part.width
        case .repeated(let part, let least, let most, _): return least == most ? part.width.map { $0 * least } : nil
        case .look, .start, .end, .edge: return 0
        }
    }

    /// The characters it can begin with, and whether it can be passed without one.
    var beginnings: (sets: [LetterSet], isPassable: Bool) {
        switch self {
        case .letter(let set): return ([set], false)
        case .sequence(let parts):
            var sets: [LetterSet] = []
            for part in parts {
                let its = part.beginnings
                sets += its.sets
                if !its.isPassable { return (sets, false) }
            }
            return (sets, true)
        case .choice(let parts):
            let all = parts.map(\.beginnings)
            return (all.flatMap(\.sets), all.contains(where: \.isPassable))
        case .group(_, let part): return part.beginnings
        case .repeated(let part, let least, _, _): return (part.beginnings.sets, least == 0 || part.beginnings.isPassable)
        case .look, .start, .end, .edge: return ([], true)
        }
    }
}

struct PatternParser {
    /// More than any text has.
    static let endless = Int.max

    private let text: Letters
    private var at = 0, ignoresCase: Bool, everyLine = false
    private(set) var groups = 1, names: [String: Int] = [:]

    init(_ pattern: String, ignoresCase: Bool) { (text, self.ignoresCase) = (pattern.letters, ignoresCase) }

    mutating func parse() -> PatternPart {
        if take("(?") {
            let flags = textUntil(")")
            if !flags.isEmpty, flags.allSatisfy({ "im".contains($0) }) {
                if flags.contains("i") { ignoresCase = true }
                if flags.contains("m") { everyLine = true }
            } else {
                at = 0
            }
        }
        let whole = choice()
        precondition(at == text.count, "a pattern with an unopened bracket")
        return whole
    }

    // MARK: Reading

    private var next: Unicode.Scalar? { at < text.count ? text[at] : nil }

    private mutating func take(_ wanted: String) -> Bool {
        let wanted = wanted.letters
        guard text[at...].starts(with: wanted) else { return false }
        at += wanted.count
        return true
    }

    private mutating func textUntil(_ end: Unicode.Scalar) -> String {
        let start = at
        while text[at] != end { at += 1 }
        at += 1
        return text[start..<(at - 1)].string
    }

    private mutating func choice() -> PatternPart {
        var parts = [sequence()]
        while take("|") { parts.append(sequence()) }
        return parts.count == 1 ? parts[0] : .choice(parts)
    }

    private mutating func sequence() -> PatternPart {
        var parts: [PatternPart] = []
        while let next, next != "|", next != ")" { parts.append(repeats(of: one())) }
        return .sequence(parts)
    }

    private mutating func repeats(of part: PatternPart) -> PatternPart {
        guard let (least, most) = times() else { return part }
        return .repeated(part, least: least, most: most, isLazy: take("?"))
    }

    private mutating func times() -> (Int, Int)? {
        if take("?") { return (0, 1) }
        if take("*") { return (0, Self.endless) }
        if take("+") { return (1, Self.endless) }
        guard take("{") else { return nil }
        let numbers = textUntil("}").split(separator: ",", omittingEmptySubsequences: false)
        let least = numbers[0].isEmpty ? 0 : Int(numbers[0])!
        return (least, numbers.count == 1 ? least : numbers[1].isEmpty ? Self.endless : Int(numbers[1])!)
    }

    // MARK: One place

    private mutating func one() -> PatternPart {
        let letter = text[at]
        at += 1
        switch letter {
        case "(": return bracket()
        case "[": return .letter(set())
        case ".": return .letter(LetterSet([0x0A...0x0A], isNegated: true))
        case "^": return .start(everyLine: everyLine)
        case "$": return .end(everyLine: everyLine)
        case "\\":
            if take("b") { return .edge(isNegated: false) }
            if take("B") { return .edge(isNegated: true) }
            switch escaped() {
            case .kind(let kind, let isNegated): return .letter(LetterSet(kinds: [(kind, isNegated)]))
            case .letter(let value): return .letter(LetterSet([value...value], ignoresCase: ignoresCase))
            }
        default: return .letter(LetterSet([letter.value...letter.value], ignoresCase: ignoresCase))
        }
    }

    private mutating func bracket() -> PatternPart {
        guard take("?") else { return group(named: nil) }
        if take("P<") { return group(named: textUntil(">")) }
        for (sign, isAhead, isNegated) in [("<=", false, false), ("<!", false, true), ("=", true, false), ("!", true, true)] where take(sign) {
            return .look(closed(), isAhead: isAhead, isNegated: isNegated)
        }
        let before = ignoresCase
        if take("i") { ignoresCase = true }
        precondition(take(":"), "a kind of bracket that no pattern of the engine has")
        defer { ignoresCase = before }
        return closed()
    }

    private mutating func group(named name: String?) -> PatternPart {
        let number = groups
        groups += 1
        if let name { names[name] = number }
        return .group(number, closed())
    }

    private mutating func closed() -> PatternPart {
        let inside = choice()
        precondition(take(")"), "a pattern with an open bracket")
        return inside
    }

    // MARK: Sets and escapes

    private enum Escaped { case letter(UInt32), kind(LetterSet.Kind, isNegated: Bool) }

    /// What follows a backslash.
    private mutating func escaped() -> Escaped {
        let letter = text[at]
        at += 1
        switch letter {
        case "w", "W": return .kind(.word, isNegated: letter == "W")
        case "d", "D": return .kind(.digit, isNegated: letter == "D")
        case "s", "S": return .kind(.space, isNegated: letter == "S")
        case "n": return .letter(0x0A)
        case "t": return .letter(0x09)
        case "x", "u":
            let length = letter == "x" ? 2 : 4
            defer { at += length }
            return .letter(UInt32(text[at..<(at + length)].string, radix: 16)!)
        default:
            precondition(!letter.properties.isAlphabetic, "an escape that no pattern of the engine has")
            return .letter(letter.value)
        }
    }

    private mutating func set() -> LetterSet {
        var ranges: [ClosedRange<UInt32>] = [], kinds: [(kind: LetterSet.Kind, isNegated: Bool)] = []
        let isNegated = take("^")
        var isFirst = true
        while isFirst || next != "]" {
            isFirst = false
            guard case .letter(let low) = member(adding: &kinds) else { continue }
            if next == "-", text[at + 1] != "]" {
                at += 1
                guard case .letter(let high) = member(adding: &kinds) else { preconditionFailure("a range without an end") }
                ranges.append(low...high)
            } else {
                ranges.append(low...low)
            }
        }
        at += 1
        return LetterSet(ranges, kinds: kinds, isNegated: isNegated, ignoresCase: ignoresCase)
    }

    private mutating func member(adding kinds: inout [(kind: LetterSet.Kind, isNegated: Bool)]) -> Escaped {
        let letter = text[at]
        at += 1
        guard letter == "\\" else { return .letter(letter.value) }
        let found = escaped()
        if case .kind(let kind, let isNegated) = found { kinds.append((kind, isNegated)) }
        return found
    }
}
