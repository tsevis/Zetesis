import Foundation

/// Bytes read as text, by the rules of the Python engine. Not with String(bytes:encoding:) here or elsewhere: it drops
/// a byte-order mark that is a part of the text.
enum Decoding {
    private static let firstHigh = 0x80
    /// Windows-1252 from 0x80 to 0x9F; the rest is as in Unicode. U+FFFD where it has no character.
    private static let windows = Array("\u{20ac}\u{fffd}\u{201a}\u{192}\u{201e}\u{2026}\u{2020}\u{2021}\u{2c6}\u{2030}\u{160}\u{2039}\u{152}\u{fffd}\u{17d}\u{fffd}\u{fffd}\u{2018}\u{2019}\u{201c}\u{201d}\u{2022}\u{2013}\u{2014}\u{2dc}\u{2122}\u{161}\u{203a}\u{153}\u{fffd}\u{17e}\u{178}".unicodeScalars)
    /// IBM's code page 437 from 0x80, for the names in a zip that does not say they are UTF-8.
    private static let ibm = Array("\u{c7}\u{fc}\u{e9}\u{e2}\u{e4}\u{e0}\u{e5}\u{e7}\u{ea}\u{eb}\u{e8}\u{ef}\u{ee}\u{ec}\u{c4}\u{c5}\u{c9}\u{e6}\u{c6}\u{f4}\u{f6}\u{f2}\u{fb}\u{f9}\u{ff}\u{d6}\u{dc}\u{a2}\u{a3}\u{a5}\u{20a7}\u{192}\u{e1}\u{ed}\u{f3}\u{fa}\u{f1}\u{d1}\u{aa}\u{ba}\u{bf}\u{2310}\u{ac}\u{bd}\u{bc}\u{a1}\u{ab}\u{bb}\u{2591}\u{2592}\u{2593}\u{2502}\u{2524}\u{2561}\u{2562}\u{2556}\u{2555}\u{2563}\u{2551}\u{2557}\u{255d}\u{255c}\u{255b}\u{2510}\u{2514}\u{2534}\u{252c}\u{251c}\u{2500}\u{253c}\u{255e}\u{255f}\u{255a}\u{2554}\u{2569}\u{2566}\u{2560}\u{2550}\u{256c}\u{2567}\u{2568}\u{2564}\u{2565}\u{2559}\u{2558}\u{2552}\u{2553}\u{256b}\u{256a}\u{2518}\u{250c}\u{2588}\u{2584}\u{258c}\u{2590}\u{2580}\u{3b1}\u{df}\u{393}\u{3c0}\u{3a3}\u{3c3}\u{b5}\u{3c4}\u{3a6}\u{398}\u{3a9}\u{3b4}\u{221e}\u{3c6}\u{3b5}\u{2229}\u{2261}\u{b1}\u{2265}\u{2264}\u{2320}\u{2321}\u{f7}\u{2248}\u{b0}\u{2219}\u{b7}\u{221a}\u{207f}\u{b2}\u{25a0}\u{a0}".unicodeScalars)

    /// UTF-8 (or UTF-16 with its byte-order mark); anything else is read as Windows-1252. limit: at how many bytes the
    /// file was cut, maybe in the middle of a letter.
    static func text(_ raw: Data, limit: Int) -> String {
        let bytes = [UInt8](raw)
        if bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]) { return utf16(bytes, isBig: bytes[0] == 0xFE) }
        let text = bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? bytes[3...] : bytes[...]
        if let read = String(validating: text, as: UTF8.self) { return read }
        if raw.count >= limit, let read = String(validating: withoutHalfLetter(text), as: UTF8.self) { return read }
        return read(bytes, high: { $0 < 0xA0 ? windows[Int($0) - firstHigh] : Unicode.Scalar($0) })
    }

    static func ibmName(_ bytes: some Sequence<UInt8>) -> String { read(bytes, high: { ibm[Int($0) - firstHigh] }) }

    private static func read(_ bytes: some Sequence<UInt8>, high: (UInt8) -> Unicode.Scalar) -> String {
        var text = String.UnicodeScalarView()
        for byte in bytes { text.append(byte < firstHigh ? Unicode.Scalar(byte) : high(byte)) }
        return String(text)
    }

    private static func utf16(_ bytes: [UInt8], isBig: Bool) -> String {
        let units = stride(from: 2, to: bytes.count - 1, by: 2).map { at in
            isBig ? UInt16(bytes[at]) << 8 | UInt16(bytes[at + 1]) : UInt16(bytes[at + 1]) << 8 | UInt16(bytes[at])
        }
        // Half a unit at the end is a letter lost, unless the half letter before it was that one already.
        let isLost = !bytes.count.isMultiple(of: 2) && !(units.last.map(UTF16.isLeadSurrogate) ?? false)
        return String(decoding: units, as: UTF16.self) + (isLost ? "\u{FFFD}" : "")
    }

    /// Without the bytes at the end that only begin a letter.
    private static func withoutHalfLetter(_ bytes: ArraySlice<UInt8>) -> ArraySlice<UInt8> {
        guard let start = bytes.suffix(3).lastIndex(where: { $0 >= 0xC0 }) else { return bytes }
        let needed = bytes[start] >= 0xF0 ? 4 : bytes[start] >= 0xE0 ? 3 : 2
        return bytes.endIndex - start < needed ? bytes[..<start] : bytes
    }
}
