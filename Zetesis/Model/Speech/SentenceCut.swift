import Foundation
import NaturalLanguage

/// Cuts a text into sentences: as macOS does, but not after an abbreviation, and after a Greek question mark too.
enum SentenceCut {
    private static let abbreviations: Set<String> = [
        "κ", "κκ", "σ", "σσ", "σελ", "βλ", "πρβλ", "τ", "τομ", "αρ", "εικ", "πιν", "κεφ", "στ", "δρ", "εκδ", "μτφρ", "επιμ", "αι", "π.χ", "μ.χ", "λ.χ", "δηλ", "υποσημ",
        "p", "pp", "fig", "figs", "vol", "vols", "no", "nos", "cf", "ed", "eds", "ch", "mr", "mrs", "ms", "dr", "prof", "st", "e.g", "i.e", "ca", "trans", "pl",
        "s", "bd", "vgl", "abb", "nr", "bzw", "z.b", "cap", "tav", "pag", "sig", "dott", "chap", "mme", "mlle", "n", "núm", "pág", "sr", "sra", "blz",
    ]

    static func cut(_ whole: SpokenSentence) -> [SpokenSentence] {
        let text = whole.text, tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var ranges: [Range<String.Index>] = []
        for range in tokenizer.tokens(for: text.startIndex..<text.endIndex) {
            if let last = ranges.last, endsShort(text[last]) {
                ranges[ranges.count - 1] = last.lowerBound..<range.upperBound
            } else {
                ranges.append(range)
            }
        }
        return ranges.flatMap { atQuestions($0, in: text) }.compactMap(whole.part)
    }

    /// Whether it stops at an abbreviation or an initial, which end no sentence.
    private static func endsShort(_ sentence: Substring) -> Bool {
        guard !sentence.contains(where: { $0.isNewline }) else { return false }
        let bare = sentence.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }
        guard bare.first == "." else { return false }
        let word = String(bare.dropFirst().prefix { $0.isLetter || $0 == "." }.reversed())
        let isInitial = word.count == 1 && word.first?.isUppercase == true
        return isInitial || abbreviations.contains(word.lowercased())
    }

    /// The Greek question mark looks like a semicolon: a capital after it begins another sentence.
    private static func atQuestions(_ range: Range<String.Index>, in text: String) -> [Range<String.Index>] {
        var cuts: [String.Index] = [range.lowerBound]
        for index in text[range].indices where text[index] == ";" || text[index] == "\u{37E}" {
            let rest = text[text.index(after: index)..<range.upperBound]
            guard rest.first?.isWhitespace == true, let next = rest.firstIndex(where: { !$0.isWhitespace }),
                  text[next].isUppercase, isGreek(text[next]) else { continue }
            cuts.append(next)
        }
        return zip(cuts, cuts.dropFirst() + [range.upperBound]).map { $0..<$1 }
    }

    static func isGreek(_ letter: Character) -> Bool {
        letter.unicodeScalars.first.map { (0x370...0x3FF).contains($0.value) || (0x1F00...0x1FFF).contains($0.value) } ?? false
    }
}

/// In which language a sentence is said.
enum SpokenLanguage {
    static let usual = "en"
    /// Fewer letters than these say little about their language: the page's is the better guess.
    private static let telling = 40
    private static let sure = 0.8

    /// The language of a page in Latin or another script; Greek is told from its letters.
    static func ofPage(_ text: String) -> String? {
        let letters = text.filter { !SentenceCut.isGreek($0) }
        guard letters.count(where: \.isLetter) >= telling else { return nil }
        return NLLanguageRecognizer.dominantLanguage(for: letters).map { code($0.rawValue) }
    }

    static func of(_ sentence: String, onPageIn page: String?) -> String {
        let letters = sentence.filter(\.isLetter)
        if letters.count(where: SentenceCut.isGreek) * 2 > letters.count { return AppVoice.greek }
        guard letters.count >= telling else { return page ?? usual }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sentence)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value >= sure else { return page ?? usual }
        return code(best.key.rawValue)
    }

    /// "el" of "el-GR".
    static func code(_ language: String) -> String { String(language.prefix { $0 != "-" }) }
}
