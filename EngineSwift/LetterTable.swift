import Foundation

/// What Python knows of each character, looked up once for the common ones: the report reads every letter of a library.
final class LetterTable: @unchecked Sendable {
    struct Traits: OptionSet {
        let rawValue: UInt8
        static let space = Traits(rawValue: 1), alphanumeric = Traits(rawValue: 2), decimal = Traits(rawValue: 4)
        static let lower = Traits(rawValue: 8), upper = Traits(rawValue: 16), title = Traits(rawValue: 32)
        /// It has a combining class, so that folding drops it.
        static let combining = Traits(rawValue: 64), letter = Traits(rawValue: 128)
    }

    static let shared = LetterTable()
    private static let common = 0x10000

    // Written once, in init; kept for as long as the program runs.
    private let traits: UnsafeMutablePointer<Traits>, lowered: UnsafeMutablePointer<UInt32>

    private init() {
        traits = .allocate(capacity: Self.common)
        lowered = .allocate(capacity: Self.common)
        for value in 0..<Self.common {
            let scalar = Unicode.Scalar(UInt32(value))
            traits[value] = scalar.map(Self.look) ?? []
            lowered[value] = scalar.map(Self.lower) ?? UInt32(value)
        }
    }

    private static func look(_ scalar: Unicode.Scalar) -> Traits {
        let known = scalar.properties, category = known.generalCategory
        var traits: Traits = []
        if scalar.isPythonSpace { traits.insert(.space) }
        if scalar.isPythonAlphanumeric { traits.insert(.alphanumeric) }
        if scalar.isDecimal { traits.insert(.decimal) }
        if known.isLowercase { traits.insert(.lower) }
        if known.isUppercase { traits.insert(.upper) }
        if category == .titlecaseLetter { traits.insert(.title) }
        if known.canonicalCombiningClass != .notReordered { traits.insert(.combining) }
        if [.uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter].contains(category) { traits.insert(.letter) }
        return traits
    }

    /// The first letter of its small form, which is all of it but for "İ".
    private static func lower(_ scalar: Unicode.Scalar) -> UInt32 { scalar.properties.lowercaseMapping.unicodeScalars.first?.value ?? scalar.value }

    func traits(of scalar: Unicode.Scalar) -> Traits { scalar.value < Self.common ? traits[Int(scalar.value)] : Self.look(scalar) }

    func lower(_ scalar: Unicode.Scalar) -> Unicode.Scalar {
        Unicode.Scalar(scalar.value < Self.common ? lowered[Int(scalar.value)] : Self.lower(scalar)) ?? scalar
    }
}
