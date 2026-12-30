import Foundation
import NaturalLanguage

/// A printed page made ready for the ear: running heads, page numbers and the marks of footnotes are left out,
/// words cut at the end of a line are whole again, and a sentence is one sentence whatever its lines.
enum SpokenPage {
    /// What a page gives: its sentences, and the one that goes on overleaf.
    struct Reading: Equatable, Sendable {
        var sentences: [SpokenSentence] = []
        var carried: SpokenSentence?
    }

    /// How many lines at the top and the foot of a page can be a running head or a page number.
    private static let edge = 2
    /// A line this much shorter than the usual one, with a capital under it, ends a heading or a paragraph.
    private static let short = 0.6
    /// More than this without a full stop is a table or a list: it is not kept for the next page.
    private static let longestCarried = 800
    private static let hyphens: Set<Character> = ["-", "\u{2010}", "\u{AD}", "¬"]
    private static let ends: Set<Character> = [".", "!", "?", ";", "\u{37E}", "…"]
    private static let closing: Set<Character> = ["\"", "'", "”", "’", "»", ")", "]"]
    /// A footnote's number, stuck to a word or to the stop after it. Short abbreviations ("vol.12") keep theirs.
    private static let mark = try? NSRegularExpression(
        pattern: #"(?<=\p{Ll}{4}|\p{Ll}{4}[.,;·:»”’)]|\p{Ll}{4}[.,;·][»”’)])\d{1,3}(?=$|[\s.,;·:»”’)])"#)

    /// `neighbours` are the texts of the pages round this one: what stands at the edge of several is no part of the book.
    static func read(_ source: String, page: Int, neighbours: [String] = [], carried: SpokenSentence? = nil, isLast: Bool = false) -> Reading {
        let lines = body(of: lines(of: source), neighbours: neighbours)
        guard !lines.isEmpty else { return Reading(sentences: carried.map { [$0] } ?? []) }
        var sentences = SentenceCut.cut(join(lines, page: page, after: carried))
        guard !isLast, let last = sentences.last, !isWhole(last.text), last.text.count < longestCarried else { return Reading(sentences: sentences) }
        sentences.removeLast()
        return Reading(sentences: sentences, carried: last)
    }

    // MARK: - Lines

    private struct Line {
        let text: String
        /// Where it begins in the page's text.
        let start: Int
    }

    private static func lines(of source: String) -> [Line] {
        var found: [Line] = []
        source.enumerateSubstrings(in: source.startIndex..., options: .byLines) { text, range, _, _ in
            guard let text, text.contains(where: { !$0.isWhitespace }) else { return }
            found.append(Line(text: text, start: NSRange(range, in: source).location))
        }
        return found
    }

    private static func body(of lines: [Line], neighbours: [String]) -> [Line] {
        let heads = Set(neighbours.flatMap { text -> [String] in
            let near = self.lines(of: text)
            return (near.prefix(edge) + near.suffix(edge)).map { key($0.text) }
        })
        func isFurniture(_ line: Line) -> Bool {
            let key = key(line.text)
            return isPageNumber(line.text) || (!key.isEmpty && heads.contains(key))
        }
        let top = lines.prefix(edge).prefix(while: isFurniture).count
        let rest = lines.dropFirst(top)
        let foot = rest.suffix(edge).reversed().prefix(while: isFurniture).count
        return Array(rest.dropLast(foot))
    }

    /// A running head without its page number, which is another on every page.
    private static func key(_ line: String) -> String {
        String(line.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter(\.isLetter))
    }

    private static func isPageNumber(_ line: String) -> Bool {
        let bare = line.filter { $0.isLetter || $0.isNumber }
        guard !bare.isEmpty else { return true }
        return bare.allSatisfy(\.isNumber) || bare.allSatisfy { "ivxlc".contains($0) }
    }

    // MARK: - Joining

    private static func join(_ lines: [Line], page: Int, after carried: SpokenSentence?) -> SpokenSentence {
        let lengths = lines.map(\.text.count).sorted(), usual = Double(lengths[lengths.count / 2])
        var whole = carried ?? SpokenSentence()
        for (n, line) in lines.enumerated() {
            let first = line.text.first { !$0.isWhitespace }
            let before = SpokenPlace(page: page, offset: line.start)
            if let last = whole.text.last, hyphens.contains(last), first?.isLowercase == true, whole.text.dropLast().last?.isLetter == true {
                let kept = whole.text.dropLast()
                whole = SpokenSentence(text: String(kept), places: Array(whole.places.prefix(kept.utf16.count)))
            } else if n > 0, Double(lines[n - 1].text.count) < usual * short, first?.isUppercase == true {
                whole = whole.adding("\n", at: before)
            } else if !whole.text.isEmpty {
                whole = whole.adding(" ", at: before)
            }
            add(line, page: page, to: &whole)
        }
        return whole
    }

    private static func add(_ line: Line, page: Int, to whole: inout SpokenSentence) {
        let text = line.text, end = text.lastIndex { !$0.isWhitespace } ?? text.startIndex
        let marks = (mark?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []).map(\.range)
        var offset = 0
        for index in text.indices {
            let letter = text[index], at = offset
            offset += letter.utf16.count
            // A soft hyphen shows only where a line is cut; the space at a line's end is the next line's to give.
            guard index <= end, letter != "\u{AD}" || index == end, !marks.contains(where: { NSLocationInRange(at, $0) }) else { continue }
            let said = GreekAccents.simple(letter)
            whole.text += said
            whole.places += (0..<said.utf16.count).map { SpokenPlace(page: page, offset: line.start + at + min($0, letter.utf16.count - 1)) }
        }
    }

    private static func isWhole(_ text: String) -> Bool {
        text.last { !closing.contains($0) }.map(ends.contains) ?? true
    }
}

/// Greek with every accent of the old spelling, said as it is written today: the Mac's Greek voice stumbles on the rest.
enum GreekAccents {
    private static let acute: Unicode.Scalar = "\u{301}"
    /// The grave and the circumflex are said as the acute.
    private static let accents: Set<Unicode.Scalar> = ["\u{300}", "\u{301}", "\u{342}"]
    private static let silent: Set<Unicode.Scalar> = ["\u{313}", "\u{314}", "\u{345}", "\u{304}", "\u{306}"]

    static func simple(_ letter: Character) -> String {
        guard let first = letter.unicodeScalars.first, (0x370...0x3FF).contains(first.value) || (0x1F00...0x1FFF).contains(first.value) else {
            return String(letter)
        }
        let kept = String(letter).decomposedStringWithCanonicalMapping.unicodeScalars.compactMap { scalar in
            silent.contains(scalar) ? nil : accents.contains(scalar) ? acute : scalar
        }
        return String(String.UnicodeScalarView(kept)).precomposedStringWithCanonicalMapping
    }
}
