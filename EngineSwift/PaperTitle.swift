/// The title and the authors of a paper (Engine/paper_title.py), whose file is often named "zhang2020" or
/// "An_efficient_image_mosaicing_met". They stand at the top of the first page, among the names of the journal and the
/// university. The line to begin from is the one the file is named after; without one, the first that reads like a title.
struct PaperTitle {
    /// Lines of the first page where a title may be, and how many it takes.
    private static let topLines = 45, maxLines = 4, titleLength = 12...220, maxAuthors = 160
    /// Long words in a file's name: better than a line of the page that has none of them.
    private static let telling = 3
    /// Words of the file's name that a line must have.
    private static let namedAfter = 2
    private static let long = 4, areWords = 0.6, mostlyLetters = 0.7
    /// A longer line is no title, and is not read to its end.
    private static let maxLine = 400
    private static let smallWords = Set(["a", "an", "and", "as", "at", "by", "de", "der", "des", "di", "en", "et", "for", "from", "in", "la", "of", "on",
                                         "or", "the", "to", "und", "une", "via", "with", "και"].map(\.letters))

    /// A name made for a file: joined words, a scan's number, "surname2020".
    private static let fileName = Pattern(#"[_+]|^\S+$|\.(?:pdf|compressed)$"#, ignoresCase: true)
    private static let notATitle = Pattern(#"(?i)https?:|www\.|doi\b|\b10\.\d{4}|@|issn|©|copyright|\bvol(?:ume)?\b|\bno\.|\bpp\.|\bp\. ?\d|see discussions|citations"#
        + #"|^reads$|see profile|publications|proceedings|journal|forum$|^pii|conference|symposium|transactions|appeared in|published in"#
        + #"|science index|academy of|research article|^article\b|preprint|\(editors?\)|university|department|institute|laborator|faculty"#
        + #"|school of|jstor|terms and conditions|citation for published|inserted by the editor|index terms|materials and methods"#
        + #"|science online|sci-hub|instructions for|working paper|bureau|avenue|to cite this|^invited|^\d{1,3}\. |recibido|aceptado"#
        + #"|\(\d{4}\)\.|\bresearch\b.*\b(?:uk|usa)\W*$|received|accepted|available online|elsevier|springer|arxiv|^\W*(?:19|20)\d\d\W*$"#
        + #"|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\w{0,8}\.? (?:19|20)\d\d"#)
    private static let ending = Pattern(#"(?i)^\W*(?:abstract|a b s t r a c t|summary|introduction|key ?words|note:|\d+ authors?:)"#
        + #"|^(?:article|conference paper|preprint|chapter|thesis|technical report)\b.*(?:·|in\b)"#)
    /// What a program wrote where a title belongs.
    static let noTitle = Pattern(#"(?i)^(?:untitled|sci-hub|pii\b|microsoft word|instructions for|title\b)|conference paper$|\.(?:qxp|qxd|indd|docx?|tex|dvi|ps)$"#)
    private static let address = Pattern(#"\{[^}\n]{1,200}\}\s?@?\S+|(?<!\S)[^\s@]{1,80}@\S+|https?:\S+|www\.\S+"#)
    private static let footnote = Pattern(#"(?<=[a-zα-ω]{3})\d$|\s\|\s\w+$"#)
    /// "Hartmann2008 Juxtapose Design as Exploration"
    private static let namedBy = Pattern(#"^(?:\d+\w? )?(?:[A-Z][a-zA-Z]+ ){0,2}?(?:[A-Z][a-zA-Z]+)? ?(?:19|20)\d\d[a-z]? "#)
    private static let rank = Pattern(#"(?i)[,(]*\s*(?:(?:senior|student|life)\s+)?(?:member|fellow),?\s*ieee\)?|\bID\b|(?<=[^\W\d_]{2}) [a-d](?=,|$)"#)
    private static let notNames = Pattern(#"(?:[^\w\s.,;&'’\-]|[\d_½¼¾¹²³])+"#), prose = Pattern(#"[a-zα-ω]{2}[.:] [A-ZΑ-Ω]"#)
    private static let invisible = Pattern(#"[\x00-\x08\x0e-\x1f\u200b-\u200f\u202a-\u202e\ufeff]"#)
    private static let word = Pattern(#"[^\W\d_]+"#)
    private static let runsOn = Pattern(#"(?i)(?:[,:\-–—&]|\b(?:a|an|the|of|for|and|with|by|from|in|on|to|using|via|through|into|between|as|der|die|und|de|la|et|για|και|της|του))$"#)
    private static let footnotes = Pattern(#"[\d*∗†‡§¶]+(?=[\s,]|$)|(?<=,)\s*,"#), camel = Pattern(#"(?<=[a-zα-ω])(?=[A-ZΑ-Ω])|[\W_\d]+"#)
    private static let emphasis = Pattern("[*#_]{1,}"), sentenceEnd = Pattern(#"[a-z]\. |\.$"#), twoDigits = Pattern(#"\d{2}"#)
    private static let bullet = Pattern(#"\s[·•|]\s"#), spaceBeforeComma = Pattern(#"\s+,"#), spaces = Pattern(#"\s+"#), commas = Pattern(#"(?:,\s*){2,}"#)
    private static let nameWord = Pattern(#"[^\W\d_]{2,}"#), joins = Pattern("[_+]+"), fileEnding = Pattern(#"(?i)\.(?:pdf|compressed)$"#)

    // The top of the first page, and the words the paper uses in its sentences.
    private let lines: [Letters]
    /// Without its lines in capitals, where every word is like an acronym.
    private let spoken: Set<Letters>
    private let used: Set<Letters>

    /// The title, as the library has it when it is one or as the first page gives it, and the authors under it. `name` is
    /// a file's, or a title that somebody gave.
    static func head(of name: Letters, firstPage: Letters, text: Letters, isFile: Bool = true) -> (title: Letters, authors: Letters) {
        PaperTitle(firstPage, text).head(of: invisible.replacing(in: name, with: ""), isFile: isFile)
    }

    private init(_ page: Letters, _ text: Letters) {
        let page = Self.invisible.replacing(in: page.composed, with: ""), text = text.composed
        lines = page.string.lines.prefix(Self.topLines).map { Self.emphasis.replacing(in: Letters($0.letters.prefix(Self.maxLine)), with: "").stripped }
        spoken = Set(text.string.lines.map(\.letters).filter { !$0.isUpper }.flatMap { Self.word.all(in: Letters($0.prefix(Self.maxLine))) })
        used = Set(Self.word.all(in: Self.address.replacing(in: text, with: " ")).filter(\.isLower))
    }

    private func head(of name: Letters, isFile: Bool) -> (Letters, Letters) {
        let isTitle = !(isFile && Self.fileName.isIn(name)) && !Self.noTitle.isIn(name)
        var at = lineNamedAfter(name)
        if at == nil, !isTitle, Self.longWords(name).count(where: used.contains) < Self.telling { at = lineLikeATitle() }
        let (title, after) = at.map(title) ?? ([], 0), authors = title.isEmpty ? [] : authors(at: after)
        if isTitle { return (small(name), authors) }
        let tidy = Self.joins.replacing(in: Self.fileEnding.replacing(in: name, with: ""), with: " ").stripped
        return (Self.titleLength.contains(title.count) ? title : Self.namedBy.replacing(in: tidy, with: ""), authors)
    }

    // MARK: Lines

    private static func longOnes(_ line: Letters) -> [Letters] { word.all(in: line).filter { $0.count >= long } }

    /// People, or places: hardly any of its words is one the paper uses in a sentence.
    private func isNames(_ line: Letters) -> Bool {
        let long = Self.longOnes(line)
        return long.isEmpty || Double(long.count { used.contains($0.lowered) }) < Self.areWords * Double(long.count)
    }

    private static func isCapitalised(_ line: Letters) -> Bool {
        let long = longOnes(line)
        return Double(long.count { $0[0].traits.contains(.upper) }) > Double(long.count) / 2
    }

    private func endsTitle(_ line: Letters, _ taken: [Letters]) -> Bool {
        guard let first = taken.first, let last = taken.last, !line.isEmpty, !Self.ending.begins(line), !Self.notATitle.isIn(line) else { return true }
        if Self.runsOn.isIn(last) { return false }
        return last.ends(with: ".!?") || Self.sentenceEnd.isIn(line) || isNames(line) || Self.isCapitalised(first) != Self.isCapitalised(line)
    }

    /// The title that begins at a line, and the line after it.
    private func title(at first: Int) -> (Letters, after: Int) {
        var taken = [lines[first]]
        for line in lines.dropFirst(first + 1).prefix(Self.maxLines - 1) {
            if endsTitle(line, taken) { break }
            taken.append(line)
        }
        let title = TitleWords.oneLine(Letters(taken.joined(separator: ["\n"]))).stripped(of: " .,:;*∗†‡\"“”")
        return (small(Self.footnote.replacing(in: title, with: "")), first + taken.count)
    }

    /// A title in capitals, set in small letters. What the paper writes only in capitals is an acronym.
    private func small(_ title: Letters) -> Letters {
        guard title.isUpper else { return title }
        return Self.word.replacing(in: title) { match in
            let word = match[0]!, low = word.lowered, start = match.start
            // Two letters before it; before the second letter of a title that is the last of all, as Python counts.
            let before = start == 0 ? nil : title[start >= 2 ? start - 2 : title.count - 1]
            if Self.smallWords.contains(low), let before, !":.–—".unicodeScalars.contains(before) { return low }
            let capital = word.capitalized
            return spoken.contains(word) && !used.contains(low) && !spoken.contains(capital) ? word : capital
        }
    }

    // MARK: Authors

    /// The names under the title, when they are there.
    private func authors(at first: Int) -> Letters {
        guard let line = lines.dropFirst(first).prefix(3).first(where: { !$0.isEmpty }) else { return [] }
        let isWrong = Self.ending.begins(line) || Self.notATitle.isIn(line) || !isNames(line) || line.count > Self.maxAuthors
        return isWrong ? [] : Self.people(line)
    }

    /// The names of a line without their footnotes; nothing when they cannot be names.
    private static func people(_ line: Letters) -> Letters {
        let line = footnotes.replacing(in: rank.replacing(in: line, with: ""), with: "")
        if twoDigits.isIn(line) { return [] }
        var names = spaceBeforeComma.replacing(in: notNames.replacing(in: bullet.replacing(in: line, with: ", "), with: " "), with: ",")
        names = spaces.replacing(in: commas.replacing(in: names, with: ", "), with: " ").stripped(of: " ,;")
        guard word.all(in: names).count(where: { $0.count >= 2 }) >= 2 else { return [] }
        return nameWord.replacing(in: names) { match in
            let name = match[0]!
            return !name.isUpper ? name : name == "AND".letters ? "and".letters : name.capitalized
        }
    }

    // MARK: Where the title begins

    private static func longWords(_ name: Letters) -> [Letters] { camel.split(name).filter { $0.count >= long }.map(TitleWords.folded) }

    /// The line with most of the words of the file's name; the first of them when they are equal.
    private func lineNamedAfter(_ name: Letters) -> Int? {
        let wanted = Self.longWords(name), used = Set(used.map(TitleWords.folded))
        guard let end = wanted.last else { return nil }
        var best: Int?, most = Self.namedAfter - 1
        for (n, line) in lines.enumerated() {
            guard let first = line.first, !Self.notATitle.isIn(line), !Self.ending.begins(line), line.count <= Self.titleLength.upperBound, ![first].isLower else { continue }
            let have = Set(Self.word.all(in: title(at: n).0).map(TitleWords.folded))
            // The name may have been cut in the middle of its last word.
            let shared = wanted.filter { have.contains($0) || ($0 == end && have.contains { $0.starts(with: end) }) }
            // A file named after its authors has the words of their line, which the paper uses in no sentence.
            if shared.count > most, shared.contains(where: used.contains) { (best, most) = (n, shared.count) }
        }
        return best
    }

    private func lineLikeATitle() -> Int? {
        for (n, line) in lines.enumerated() {
            if Self.ending.begins(line) { return nil }
            let letters = line.count { $0.traits.contains(.letter) }
            if line.count >= Self.titleLength.lowerBound, ![line[0]].isLower, Double(letters) >= Self.mostlyLetters * Double(line.count),
               line.split(whereSeparator: { $0.traits.contains(.space) }).count > 1, !Self.notATitle.isIn(line), !isNames(line) {
                return overProse(n)
            }
        }
        return nil
    }

    /// The line itself, or the one over it when it begins the paper's first paragraph.
    private func overProse(_ first: Int) -> Int {
        let text = Letters(lines.dropFirst(first).prefix(Self.maxLines).joined(separator: [" "]))
        guard Self.prose.isIn(text), !Self.isCapitalised(lines[first]), let over = lines[..<first].lastIndex(where: { !$0.isEmpty }) else { return first }
        return lines[over].count >= Self.titleLength.lowerBound && !Self.notATitle.isIn(lines[over]) ? over : first
    }
}
