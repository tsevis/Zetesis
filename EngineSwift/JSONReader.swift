import Foundation

/// Reads JSON the way Python's json.loads does, NaN and Infinity included.
struct JSONReader {
    struct Malformed: LocalizedError {
        let what: String, at: Int
        var errorDescription: String? { "not JSON: \(what) at byte \(at)" }
    }

    private static let maxDepth = 500
    private let bytes: [UInt8], mendsHalves: Bool
    private var at = 0

    /// Half of a character, which no text of ours can hold, is an error; in what strangers wrote it may be mended.
    static func read(_ data: Data, mendingHalves: Bool = false) throws -> JSONValue {
        guard String(validating: data, as: UTF8.self) != nil else { throw Malformed(what: "text that is not UTF-8", at: 0) }
        var reader = JSONReader(bytes: [UInt8](data), mendsHalves: mendingHalves)
        let value = try reader.value(depth: 0)
        reader.skipSpace()
        guard reader.at == reader.bytes.count else { throw reader.malformed("more after the end") }
        return value
    }

    private init(bytes: [UInt8], mendsHalves: Bool) { (self.bytes, self.mendsHalves) = (bytes, mendsHalves) }

    private func malformed(_ what: String) -> Malformed { Malformed(what: what, at: at) }
    private var next: UInt8? { at < bytes.count ? bytes[at] : nil }

    private mutating func skipSpace() {
        while let byte = next, byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09 { at += 1 }
    }

    private mutating func take(_ character: Unicode.Scalar) -> Bool {
        guard next == UInt8(ascii: character) else { return false }
        at += 1
        return true
    }

    private mutating func value(depth: Int) throws -> JSONValue {
        guard depth < Self.maxDepth else { throw malformed("nested too deep") }
        skipSpace()
        switch next {
        case UInt8(ascii: "{"): return try object(depth: depth)
        case UInt8(ascii: "["): return try array(depth: depth)
        case UInt8(ascii: "\""): return .string(try string())
        default: return try word() ?? number()
        }
    }

    private mutating func word() -> JSONValue? {
        let words: [(String, JSONValue)] = [("true", .bool(true)), ("false", .bool(false)), ("null", .null), ("NaN", .double(.nan)),
                                            ("Infinity", .double(.infinity)), ("-Infinity", .double(-.infinity))]
        for (word, value) in words where bytes[at...].starts(with: word.utf8) {
            at += word.utf8.count
            return value
        }
        return nil
    }

    private mutating func object(depth: Int) throws -> JSONValue {
        at += 1
        var found = JSONObject()
        skipSpace()
        if take("}") { return .object(found) }
        while true {
            skipSpace()
            guard next == UInt8(ascii: "\"") else { throw malformed("a key was expected") }
            let key = ExactText(try string())
            skipSpace()
            guard take(":") else { throw malformed("a colon was expected") }
            found[key] = try value(depth: depth + 1)
            skipSpace()
            if take("}") { return .object(found) }
            guard take(",") else { throw malformed("a comma was expected") }
        }
    }

    private mutating func array(depth: Int) throws -> JSONValue {
        at += 1
        var found: [JSONValue] = []
        skipSpace()
        if take("]") { return .array(found) }
        while true {
            found.append(try value(depth: depth + 1))
            skipSpace()
            if take("]") { return .array(found) }
            guard take(",") else { throw malformed("a comma was expected") }
        }
    }

    private mutating func digits() -> Int {
        let start = at
        while let byte = next, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) { at += 1 }
        return at - start
    }

    private mutating func number() throws -> JSONValue {
        let start = at
        _ = take("-")
        if !take("0") { guard digits() > 0 else { throw malformed("a value was expected") } }
        var isWhole = true
        // A point or an exponent with no digits after it is not a part of the number.
        for lead in [".", "eE"] {
            let before = at
            guard let byte = next, lead.utf8.contains(byte) else { continue }
            at += 1
            if lead != ".", next == UInt8(ascii: "+") || next == UInt8(ascii: "-") { at += 1 }
            if digits() > 0 { isWhole = false } else { at = before }
        }
        let text = String(decoding: bytes[start..<at], as: UTF8.self)
        if isWhole { return .integer(text == "-0" ? "0" : text) }
        guard let double = Double(text) else { throw malformed("a number was expected") }
        return .double(double)
    }

    private mutating func string() throws -> String {
        at += 1
        var found: [UInt8] = []
        while at < bytes.count {
            let run = at
            while at < bytes.count, bytes[at] >= 0x20, bytes[at] != UInt8(ascii: "\""), bytes[at] != UInt8(ascii: "\\") { at += 1 }
            found.append(contentsOf: bytes[run..<at])
            guard let byte = next else { break }
            at += 1
            switch byte {
            case UInt8(ascii: "\""): return String(decoding: found, as: UTF8.self)
            case UInt8(ascii: "\\"): found.append(contentsOf: try escaped())
            default: throw malformed("a control character in a string")
            }
        }
        throw malformed("a string without an end")
    }

    private mutating func escaped() throws -> [UInt8] {
        guard let byte = next else { throw malformed("a string without an end") }
        at += 1
        switch Unicode.Scalar(byte) {
        case "\"", "\\", "/": return [byte]
        case "b": return [0x08]
        case "f": return [0x0C]
        case "n": return [0x0A]
        case "r": return [0x0D]
        case "t": return [0x09]
        case "u": return Array(String(try scalar()).utf8)
        default: throw malformed("an unknown escape")
        }
    }

    private mutating func scalar() throws -> Unicode.Scalar {
        let first = try hex()
        if let scalar = Unicode.Scalar(first) { return scalar }
        let after = at
        if first < 0xDC00, take("\\"), take("u") {
            let second = try hex()
            if (0xDC00...0xDFFF).contains(second), let scalar = Unicode.Scalar(0x10000 + (first - 0xD800) << 10 + (second - 0xDC00)) { return scalar }
        }
        guard mendsHalves else { throw malformed("half a character") }
        at = after
        return "\u{FFFD}"
    }

    private mutating func hex() throws -> UInt32 {
        guard at + 4 <= bytes.count else { throw malformed("a string without an end") }
        var value: UInt32 = 0
        for byte in bytes[at..<at + 4] {
            guard let digit = Character(Unicode.Scalar(byte)).hexDigitValue else { throw malformed("four hexadecimal digits were expected") }
            value = value << 4 + UInt32(digit)
        }
        at += 4
        return value
    }
}
