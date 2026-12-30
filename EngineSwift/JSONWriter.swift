import Foundation

/// Writes JSON byte for byte as Python's json.dumps(value, ensure_ascii=False) does, so that a file means the
/// same to both engines and changes only where its content did.
struct JSONWriter {
    private let indent: Int?, isASCII: Bool
    private var out: [UInt8] = []

    /// indent: as json.dumps has it; nil for everything on one line.
    static func write(_ value: JSONValue, indent: Int? = nil) -> Data {
        var writer = JSONWriter(indent: indent, isASCII: false)
        writer.write(value, depth: 0)
        return Data(writer.out)
    }

    /// As json.dumps(value), which spells out every letter past ASCII. The stamps of what was made from the index are
    /// made of it.
    static func inASCII(_ value: JSONValue) -> String {
        var writer = JSONWriter(indent: nil, isASCII: true)
        writer.write(value, depth: 0)
        return String(decoding: writer.out, as: UTF8.self)
    }

    private init(indent: Int?, isASCII: Bool) { (self.indent, self.isASCII) = (indent, isASCII) }

    private mutating func put(_ text: String) { out.append(contentsOf: text.utf8) }

    private mutating func write(_ value: JSONValue, depth: Int) {
        switch value {
        case .null: put("null")
        case .bool(let bool): put(bool ? "true" : "false")
        case .integer(let digits): put(digits)
        case .double(let double): put(double.asPython)
        case .text(let text): write(text.string)
        case .array(let array):
            list(array, "[", "]", depth: depth) { $0.write($1, depth: depth + 1) }
        case .object(let object):
            list(object.keys, "{", "}", depth: depth) {
                $0.write($1.string)
                $0.put(": ")
                $0.write(object[$1] ?? .null, depth: depth + 1)
            }
        }
    }

    private mutating func list<Item>(_ items: [Item], _ open: String, _ close: String, depth: Int, _ write: (inout Self, Item) -> Void) {
        put(open)
        for (n, item) in items.enumerated() {
            if n > 0 { put(indent == nil ? ", " : ",") }
            newLine(depth + 1)
            write(&self, item)
        }
        if !items.isEmpty { newLine(depth) }
        put(close)
    }

    private mutating func newLine(_ depth: Int) {
        guard let indent else { return }
        put("\n" + String(repeating: " ", count: indent * depth))
    }

    private mutating func write(_ string: String) {
        put("\"")
        if isASCII, !string.utf8.allSatisfy({ $0 < 0x80 }) {
            for scalar in string.unicodeScalars { scalar.isASCII ? write(ascii: UInt8(scalar.value)) : spell(scalar) }
        } else {
            for byte in string.utf8 { write(ascii: byte) }
        }
        put("\"")
    }

    private mutating func spell(_ scalar: Unicode.Scalar) {
        for unit in String(scalar).utf16 {
            let digits = String(unit, radix: 16)
            put("\\u" + String(repeating: "0", count: 4 - digits.count) + digits)
        }
    }

    /// A byte of ASCII, or of a letter that is written as it is.
    private mutating func write(ascii byte: UInt8) {
        switch byte {
        case UInt8(ascii: "\""): put("\\\"")
        case UInt8(ascii: "\\"): put("\\\\")
        case 0x08: put("\\b")
        case 0x09: put("\\t")
        case 0x0A: put("\\n")
        case 0x0C: put("\\f")
        case 0x0D: put("\\r")
        case ..<0x20: put("\\u00" + (byte < 0x10 ? "0" : "") + String(byte, radix: 16))
        default: out.append(byte)
        }
    }
}

extension Double {
    /// The number as Python prints it. Both languages choose the same digits, the fewest that name the number;
    /// they differ in when they turn to an exponent.
    var asPython: String {
        if isNaN { return "NaN" }
        let sign = self.sign == .minus ? "-" : ""
        if isInfinite { return sign + "Infinity" }
        if self == 0 { return sign + "0.0" }
        let parts = "\(magnitude)".lowercased().split(separator: "e")
        let mantissa = parts[0].split(separator: ".")
        let whole = mantissa[0], all = whole + (mantissa.count > 1 ? mantissa[1] : "")
        let leading = all.prefix { $0 == "0" }.count
        var digits = String(all.dropFirst(leading))
        while digits.count > 1, digits.last == "0" { digits.removeLast() }
        let power = whole.count - 1 - leading + (parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
        guard (-4..<16).contains(power) else {
            let rest = digits.dropFirst()
            return sign + digits.prefix(1) + (rest.isEmpty ? "" : "." + rest) + "e" + (power < 0 ? "-" : "+")
                + (abs(power) < 10 ? "0" : "") + "\(abs(power))"
        }
        if power < 0 { return sign + "0." + String(repeating: "0", count: -power - 1) + digits }
        let padded = digits.padding(toLength: Swift.max(digits.count, power + 2), withPad: "0", startingAt: 0)
        return sign + padded.prefix(power + 1) + "." + padded.dropFirst(power + 1)
    }
}
