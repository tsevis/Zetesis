/// Titles taken apart, so that one book is told from another however it is written (the words of Engine/citations.py).
enum TitleWords {
    /// Words that every title may have.
    static let common = Set(["the", "a", "an", "of", "and", "in", "on", "for", "to", "with", "from", "by", "de", "la", "le", "les", "der", "die",
                             "das", "und", "des", "et", "il", "i", "e", "di", "del", "l", "d", "s", "its"].map(\.letters))
    private static let word = Pattern(#"[^\W_]+"#), possessive = Pattern(#"['’]s\b"#)
    /// Up to the first new line, then past the others: `\s*\n\s*` would try every way to share many of them out.
    private static let joined = Pattern("(\\w)[-\u{AD}][^\\S\\n]*\\n\\s*(\\w)")
    private static let subtitle = Pattern(#"[:;(]|(?<!\bMr)(?<!\bMrs)(?<!\bMs)(?<!\bDr)(?<!\bSt)(?<!\bSte)(?<!\bProf)(?<!\bVol)(?<!\bNo)\. |—| – "#)

    /// Runs of letters and digits.
    static func all(_ text: Letters) -> [Letters] { word.all(in: text) }

    /// Small letters without accents. Made small first: the other way round, a few letters would come out otherwise.
    static func folded(_ text: Letters) -> Letters { text.lowered.folded }

    /// The words that tell one title from another, folded.
    static func of(_ text: Letters) -> [Letters] { all(folded(possessive.replacing(in: text, with: "s"))).filter { !common.contains($0) } }

    /// The title without its subtitle.
    static func main(_ title: Letters) -> Letters { subtitle.split(title)[0].stripped(of: " ,.") }

    /// On one line, its broken words whole.
    static func oneLine(_ text: Letters) -> Letters {
        let whole = joined.replacing(in: text) { $0[1]! + $0[2]! }
        var line: Letters = [], isInSpace = false
        line.reserveCapacity(whole.count)
        for letter in whole {
            let isSpace = letter.traits.contains(.space)
            if !isSpace { line.append(letter) } else if !isInSpace { line.append(" ") }
            isInSpace = isSpace
        }
        return line
    }

    /// Only the letters and digits, without accents or case: a title broken over lines is still whole.
    static func squeezed(_ text: Letters) -> Letters {
        let small = text.lowered
        return (small.isASCII ? small : small.string.decomposedStringWithCompatibilityMapping.letters).filter { $0.traits.contains(.alphanumeric) }
    }

    private static let shortestStem = 4

    /// One form for "design", "designs", "designer's" as files write it, and "designing".
    static func stem(_ word: Letters) -> Letters {
        for ending in ["ing", "s"].map(\.letters) where word.suffix(ending.count).elementsEqual(ending) {
            if !word.suffix(2).elementsEqual("ss".letters), word.count - ending.count >= shortestStem { return Letters(word.dropLast(ending.count)) }
        }
        return word
    }

    static func stems(_ text: Letters) -> [Letters] { of(text).map(stem) }
}
