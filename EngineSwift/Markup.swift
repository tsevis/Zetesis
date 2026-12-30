import Foundation

/// The text of HTML and Markdown, without its signs. Every search below stops at the next sign that could start the same
/// thing again: a file of nothing but such signs is read once, not once for each of them.
enum Markup {
    private static let less = UInt8(ascii: "<"), greater = UInt8(ascii: ">"), space = UInt8(ascii: " ")

    /// Every tag, and a space in its place.
    static func withoutTags(_ body: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [], at = 0
        out.reserveCapacity(body.count)
        while at < body.count {
            if body[at] == less, let end = body[(at + 1)...].firstIndex(where: { $0 == less || $0 == greater }), body[end] == greater, end > at + 1 {
                out.append(space)
                at = end + 1
            } else {
                out.append(body[at])
                at += 1
            }
        }
        return out
    }

    /// The pictures of Markdown, ![…](…): where each stands and what it names.
    static func pictures(in text: [UInt8]) -> [(range: Range<Int>, name: String)] {
        var found: [(Range<Int>, String)] = [], at = 0
        while let start = text[at...].firstIndex(of: UInt8(ascii: "!")) {
            at = start + 1
            guard let picture = picture(in: text, at: start) else { continue }
            found.append(picture)
            at = picture.range.upperBound
        }
        return found
    }

    private static func picture(in text: [UInt8], at start: Int) -> (range: Range<Int>, name: String)? {
        guard text[(start + 1)...].first == UInt8(ascii: "[") else { return nil }
        guard let close = text[(start + 2)...].firstIndex(where: { $0 == UInt8(ascii: "[") || $0 == UInt8(ascii: "]") }), text[close] == UInt8(ascii: "]"),
              text[(close + 1)...].first == UInt8(ascii: "(") else { return nil }
        let name = close + 2
        guard let end = text[name...].firstIndex(where: { $0 == UInt8(ascii: "(") || $0 == UInt8(ascii: ")") }), text[end] == UInt8(ascii: ")"), end > name
        else { return nil }
        return (start..<(end + 1), String(decoding: text[name..<end], as: UTF8.self))
    }

    static func withoutPictures(_ text: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [], at = 0
        for (range, _) in pictures(in: text) {
            out += text[at..<range.lowerBound]
            out.append(space)
            at = range.upperBound
        }
        return out + text[at...]
    }

    /// Without the script and style elements, which hold no text of the book. One that is never closed stays as it is,
    /// and no later one of its kind is looked for: what did not close the first cannot close the next.
    static func withoutUnshown(_ body: [UInt8]) -> [UInt8] {
        let small = body.map { (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains($0) ? $0 + 0x20 : $0 }
        var closable = ["script", "style"].map { (opens: Array("<\($0)".utf8), closes: Array("</\($0)>".utf8)) }
        var out: [UInt8] = [], at = 0, from = 0
        while let start = small[from...].firstIndex(of: less) {
            from = start + 1
            guard let kind = closable.firstIndex(where: { small[start...].starts(with: $0.opens) && !isWord(body, at: start + $0.opens.count) }) else { continue }
            guard let end = find(closable[kind].closes, in: small, from: start + closable[kind].opens.count) else {
                closable.remove(at: kind)
                continue
            }
            out += body[at..<start]
            out.append(space)
            at = end
            from = end
        }
        return out + body[at...]
    }

    /// Where the word ends, first found after from.
    private static func find(_ word: [UInt8], in text: [UInt8], from: Int) -> Int? {
        var at = from
        while let start = text[at...].firstIndex(of: word[0]) {
            if text[start...].starts(with: word) { return start + word.count }
            at = start + 1
        }
        return nil
    }

    private static func isWord(_ text: [UInt8], at: Int) -> Bool {
        String(decoding: text[at...].prefix(4), as: UTF8.self).unicodeScalars.first?.isWord ?? false
    }

    // MARK: Characters by name and number

    private static let maxName = 32
    private static let endsName: Set<Unicode.Scalar> = ["\t", "\n", "\u{c}", " ", "<", "&", "#", ";"]

    /// html.unescape() of Python: what the browsers read, names without their semicolon and wrong numbers included.
    static func unescaped(_ text: String) -> String {
        guard text.utf8.contains(UInt8(ascii: "&")) else { return text }
        let scalars = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView(), at = 0
        while at < scalars.count {
            guard scalars[at] == "&", let (character, next) = number(scalars, at + 1) ?? name(scalars, at + 1) else {
                out.append(scalars[at])
                at += 1
                continue
            }
            out.append(contentsOf: character.unicodeScalars)
            at = next
        }
        return String(out)
    }

    private static func number(_ text: [Unicode.Scalar], _ start: Int) -> (String, Int)? {
        guard start < text.count, text[start] == "#" else { return nil }
        let isHexadecimal = start + 1 < text.count && (text[start + 1] == "x" || text[start + 1] == "X"), first = start + (isHexadecimal ? 2 : 1)
        var at = first, value: UInt32 = 0
        while at < text.count, text[at].isASCII, let digit = Character(text[at]).hexDigitValue, isHexadecimal || digit < 10 {
            value = min(value * (isHexadecimal ? 16 : 10) + UInt32(digit), 0x110000)  // past every character, and stays there
            at += 1
        }
        guard at > first else { return nil }
        return (character(value), at < text.count && text[at] == ";" ? at + 1 : at)
    }

    private static func character(_ value: UInt32) -> String {
        if let other = HTMLEntities.replaced[value].flatMap(Unicode.Scalar.init) { return String(other) }
        guard let scalar = Unicode.Scalar(value) else { return "\u{FFFD}" }
        return isNoCharacter(value) ? "" : String(scalar)
    }

    /// The numbers that HTML gives to nothing (html._invalid_codepoints).
    private static func isNoCharacter(_ value: UInt32) -> Bool {
        (0x1...0x8).contains(value) || (0xE...0x1F).contains(value) || (0x7F...0x9F).contains(value) || (0xFDD0...0xFDEF).contains(value)
            || value == 0xB || value & 0xFFFE == 0xFFFE
    }

    private static func name(_ text: [Unicode.Scalar], _ start: Int) -> (String, Int)? {
        let letters = text[start...].prefix(maxName).prefix { !endsName.contains($0) }
        guard !letters.isEmpty else { return nil }
        let hasEnd = letters.endIndex < text.count && text[letters.endIndex] == ";"
        let name = String(String.UnicodeScalarView(letters)) + (hasEnd ? ";" : "")
        if let found = HTMLEntities.named[Substring(name)] { return (found, letters.endIndex + (hasEnd ? 1 : 0)) }
        // The longest beginning that is a name; what follows it stays.
        for length in stride(from: name.unicodeScalars.count - 1, to: 1, by: -1) {
            if let found = HTMLEntities.named[Substring(name.unicodeScalars.prefix(length))] { return (found, start + length) }
        }
        return nil
    }
}
