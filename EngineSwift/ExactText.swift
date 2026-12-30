/// Text that equals only text of the same bytes. Swift takes "ά" written as one character and as two for the
/// same string; in the library's files they are two names, and the Python engine keeps two books apart by them.
struct ExactText: Hashable, Sendable, ExpressibleByStringLiteral {
    let string: String

    init(_ string: String) { self.string = string }
    init(stringLiteral value: String) { string = value }

    static func == (a: Self, b: Self) -> Bool { a.string.utf8.elementsEqual(b.string.utf8) }

    func hash(into hasher: inout Hasher) {
        for byte in string.utf8 { hasher.combine(byte) }
        hasher.combine(0xFF as UInt8)  // in no UTF-8 text: where this one ends
    }
}

extension String {
    /// Without the white space at both ends, as Python's str.strip() has it.
    var stripped: String {
        let scalars = unicodeScalars
        guard let first = scalars.firstIndex(where: { !$0.isPythonSpace }),
              let last = scalars.lastIndex(where: { !$0.isPythonSpace }) else { return "" }
        return String(scalars[first...last])
    }
}

private extension Unicode.Scalar {
    /// White_Space of Unicode, and the four separators that Python counts as space too.
    var isPythonSpace: Bool { properties.isWhitespace || (0x1C...0x1F).contains(value) }
}
