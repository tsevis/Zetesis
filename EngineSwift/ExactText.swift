/// Text that equals only text of the same bytes. Swift takes "ά" written as one character and as two for the
/// same string; in the library's files they are two names, and the Python engine keeps two books apart by them.
struct ExactText: Hashable, Comparable, Sendable, ExpressibleByStringLiteral {
    let string: String

    init(_ string: String) { self.string = string }
    init(stringLiteral value: String) { string = value }

    static func == (a: Self, b: Self) -> Bool { a.string.utf8.elementsEqual(b.string.utf8) }

    /// By code point, as Python sorts: UTF-8 keeps that order.
    static func < (a: Self, b: Self) -> Bool { a.string.utf8.lexicographicallyPrecedes(b.string.utf8) }

    func hash(into hasher: inout Hasher) {
        for byte in string.utf8 { hasher.combine(byte) }
        hasher.combine(0xFF as UInt8)  // in no UTF-8 text: where this one ends
    }
}
