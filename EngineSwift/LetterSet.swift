/// The characters that one place of a pattern takes, by the rules of Python's re.
struct LetterSet {
    enum Kind { case word, digit, space }

    /// What the set was written as. Its rules are asked only for characters past ASCII.
    private final class Rules {
        let ranges: [ClosedRange<UInt32>], kinds: [(kind: Kind, isNegated: Bool)], isNegated: Bool, ignoresCase: Bool

        init(_ ranges: [ClosedRange<UInt32>], _ kinds: [(kind: Kind, isNegated: Bool)], isNegated: Bool, ignoresCase: Bool) {
            (self.ranges, self.kinds, self.isNegated, self.ignoresCase) = (ranges, kinds, isNegated, ignoresCase)
        }

        func hold(_ scalar: Unicode.Scalar) -> Bool {
            let scalar = ignoresCase ? LetterTable.shared.lower(scalar) : scalar, value = scalar.value
            for range in ranges where range.contains(value) { return !isNegated }
            if kinds.isEmpty { return isNegated }
            let traits = scalar.traits
            return kinds.contains { kind, isNot in
                switch kind {
                case .word: (scalar == "_" || traits.contains(.alphanumeric)) != isNot
                case .digit: traits.contains(.decimal) != isNot
                case .space: traits.contains(.space) != isNot
                }
            } != isNegated
        }
    }

    /// One bit for each character of ASCII.
    private(set) var low: UInt64 = 0, high: UInt64 = 0
    private let rules: [Rules]

    init(_ ranges: [ClosedRange<UInt32>] = [], kinds: [(kind: Kind, isNegated: Bool)] = [], isNegated: Bool = false, ignoresCase: Bool = false) {
        let small = ignoresCase ? ranges.flatMap(Self.caseless) : ranges
        self.init(rules: [Rules(small, kinds, isNegated: isNegated, ignoresCase: ignoresCase)])
        for value in UInt32(0)..<128 where rules[0].hold(Unicode.Scalar(UInt8(value))) {
            if value < 64 { low |= 1 << UInt64(value) } else { high |= 1 << UInt64(value - 64) }
        }
    }

    private init(rules: [Rules]) { self.rules = rules }

    static func any(of sets: [LetterSet]) -> LetterSet {
        var all = LetterSet(rules: sets.flatMap(\.rules))
        for set in sets { all.low |= set.low; all.high |= set.high }
        return all
    }

    @inline(__always)
    func contains(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        if value < 64 { return low >> UInt64(value) & 1 == 1 }
        if value < 128 { return high >> UInt64(value - 64) & 1 == 1 }
        return holdsWide(scalar)
    }

    private func holdsWide(_ scalar: Unicode.Scalar) -> Bool {
        for rule in rules where rule.hold(scalar) { return true }
        return false
    }

    // MARK: Without case

    /// Small letters that Python takes for one another (re._casefix).
    private static let alike: [[UInt32]] = [
        [0x69, 0x131], [0x73, 0x17F], [0xB5, 0x3BC], [0x345, 0x3B9, 0x1FBE], [0x390, 0x1FD3], [0x3B0, 0x1FE3], [0x3B2, 0x3D0], [0x3B5, 0x3F5],
        [0x3B8, 0x3D1], [0x3BA, 0x3F0], [0x3C0, 0x3D6], [0x3C1, 0x3F1], [0x3C2, 0x3C3], [0x3C6, 0x3D5], [0x432, 0x1C80], [0x434, 0x1C81],
        [0x43E, 0x1C82], [0x441, 0x1C83], [0x442, 0x1C84, 0x1C85], [0x44A, 0x1C86], [0x463, 0x1C87], [0x1C88, 0xA64B], [0x1E61, 0x1E9B],
        [0xFB05, 0xFB06],
    ]

    private static func caseless(_ range: ClosedRange<UInt32>) -> [ClosedRange<UInt32>] {
        range.flatMap { value -> [ClosedRange<UInt32>] in
            let small = Unicode.Scalar(value).map(LetterTable.shared.lower)?.value ?? value
            return (alike.first { $0.contains(small) } ?? [small]).map { $0...$0 }
        }
    }
}
