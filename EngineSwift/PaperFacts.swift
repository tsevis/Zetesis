import Foundation

/// What a paper's own pages tell beside its title: when it is from, what it is about, and whose it is
/// (Engine/paper_facts.py).
enum PaperFacts {
    /// The newest year of a list counts when so many of its works have it or a later one: scans misread.
    private static let citedTwice = 2
    /// Letters of the first page, squeezed, that hold its authors, and its title.
    private static let head = 2500, topLength = 500
    private static let minAbstract = 40, maxAbstract = 900, minSurname = 3

    private static let year = Pattern(#"(?<!\d)(?:19[5-9]\d|20[0-4]\d)(?!\d)"#), pages = Pattern(#"\d{3,4}\s?[-–—]\s?\d{3,4}"#)
    private static let yearInName = Pattern(#"(?<=[^\W\d])(?:19[5-9]\d|20[0-4]\d)(?!\d)"#), numbered = Pattern(#"\d{4}\."#)
    private static let abstract = Pattern(#"(?im)^[^\w\n]{0,9}(?:abstract|a b s t r a c t|summary|περίληψη|résumé|zusammenfassung|resumen)\b[^\w\n]{0,9}\s{0,9}"#)
    private static let after = Pattern(#"(?im)^[^\w\n]{0,9}(?:(?:\d|I)\.?[^\S\n]{1,9})?(?:introduction|keywords?|key words|index terms|categories and subject|ccs concepts|general terms"#
        + #"|additional key|acm reference|εισαγωγή|λέξεις[- ]κλειδιά)\b|^#"#)
    private static let initials = Pattern(#"(?:[^\W\d_]\.[ \-]?)+"#)
    private static let surnameFirst = Pattern(#"((?:(?i:van|von|der|den|ter|de|di|da|del|della|la|le|el|al) ){0,3}[^\W\d_][\w'’\-]+),? ((?:[^\W\d_]\.[ \-]?)+)(?=,|;| and | & |$)"#)
    private static let apart = Pattern(#"[;&]| and "#), several = Pattern(#"[,;&]| and "#), marks = Pattern(#"[*_`]+"#), blankLine = Pattern(#"\n\s*\n"#)
    private static let thisYear = Calendar(identifier: .gregorian).component(.year, from: Date())

    private static func number(_ year: Letters) -> Int { year.reduce(0) { $0 * 10 + Int($1.properties.numericValue ?? 0) } }

    /// The year before which a paper with this list cannot have been written; 0 when the list tells none.
    private static func newestCited(_ list: Letters) -> Int {
        let newest = WorkListed.entries(in: list).compactMap { entry in
            year.all(in: pages.replacing(in: entry, with: " ")).map(number).filter { $0 <= thisYear }.max()
        }
        return newest.count >= citedTwice ? newest.sorted(by: >)[citedTwice - 1] : 0
    }

    /// The year in the paper's number, or in its file's name: "Hausner2001_Mosaics".
    static func yearNamed(file: Letters, arxiv: Letters) -> Letters {
        numbered.begins(arxiv) ? "20".letters + arxiv.prefix(2) : yearInName.search(file)?[0] ?? []
    }

    /// The year its first page repeats.
    static func yearPrinted(_ page: Letters, list: Letters) -> Letters {
        let earliest = newestCited(list)
        return year.all(in: page).filter { (earliest...max(earliest, thisYear)).contains(number($0)) && number($0) <= thisYear }.tally.largest?.key ?? []
    }

    /// The letters among which its title is. An abstract may name other works.
    static func top(of page: Letters) -> Letters {
        let ends = [abstract, after].compactMap { $0.search(page)?.start }.filter { $0 > 0 }
        return Letters(TitleWords.squeezed(page.cut(0, ends.min() ?? page.count)).prefix(topLength))
    }

    /// The paper's own words on what it is about.
    static func abstract(of page: Letters) -> Letters {
        guard let begins = abstract.search(page) else { return [] }
        let text = page.cut(begins.end, begins.end + 2 * maxAbstract)
        let own = marks.replacing(in: after.search(text).map { text.cut(0, $0.start) } ?? text, with: "").stripped
        // What stands first may be the end of another column: the abstract is where a sentence begins.
        let parts = blankLine.split(own)
        let start = parts.firstIndex { part in !part.isEmpty && !(part.first { !$0.traits.contains(.space) }.map { [$0].isLower } ?? false) } ?? parts.count
        let whole = TitleWords.oneLine(Letters(parts[start...].joined(separator: ["\n"]))).stripped
        let told = whole.count > maxAbstract ? wholeSentences(Letters(whole.prefix(maxAbstract))) : whole
        return told.count >= minAbstract ? told : []
    }

    private static func wholeSentences(_ text: Letters) -> Letters {
        let end = text.indices.dropLast().last { [".", "?", "!"].contains(text[$0]) && text[$0 + 1] == " " } ?? -1
        if end > minAbstract { return text.cut(0, end + 1) }
        return text.cut(0, text.lastIndex(of: " ") ?? text.count) + ["…"]
    }

    private static func lastWord(_ name: Letters) -> Letters { Letters(name.split(separator: " ", omittingEmptySubsequences: false).last ?? []) }

    /// An author of the paper stands on its first page; whoever saved the file does not.
    static func isNamed(_ author: Letters, on page: Letters) -> Bool {
        let first = apart.split(author)[0], surname = TitleWords.squeezed(lastWord(Letters(first.prefix { $0 != "," })))
        // "Li" is inside many words: a short surname is looked for with the name before it.
        let known = surname.count >= minSurname ? surname : TitleWords.squeezed(first)
        return known.count >= minSurname && Letters(TitleWords.squeezed(page).prefix(head)).holds(known)
    }

    /// The authors as the paper has them, or as others list them when it has only the first of them.
    static func fuller(_ own: Letters, _ listed: Letters) -> Letters {
        if own.isEmpty { return listed }
        let isOne = !several.isIn(own) && several.isIn(listed)
        return isOne && TitleWords.squeezed(listed).holds(TitleWords.squeezed(lastWord(own))) ? listed : own
    }

    private static let spacedInitials = Pattern(#"\b([^\W\d_a-z]) ([^\W\d_a-z])(?=,)"#), spaceBeforeComma = Pattern(#"\s+,"#)
    private static let endsInInitial = Pattern(#"\b[^\W\d_]$"#), lastLetter = Pattern(#"([^\W\d_])$"#), others = Pattern(#"(?i)\b(?:and|et al)\b"#)

    /// "KIM J., PELLACINI F" as it stands in a list of works, and "Kim, J.", as "J. Kim, F. Pellacini".
    static func inOrder(_ author: Letters) -> Letters {
        let author = spacedInitials.replacing(in: spaceBeforeComma.replacing(in: author, with: ",")) { $0[1]! + $0[2]! }
        let text = endsInInitial.isIn(author) ? lastLetter.replacing(in: author) { $0[1]! + ["."] } : author
        let found = surnameFirst.matches(in: text)
        // What is left over would be somebody lost, or half a surname.
        guard !found.isEmpty, !initials.begins(text),
              TitleWords.squeezed(others.replacing(in: surnameFirst.replacing(in: text, with: ""), with: "")).isEmpty else { return author }
        let names = found.map { match in match[2]!.stripped + [" "] + (match[1]!.isUpper ? match[1]!.titled : match[1]!) }
        return Letters(names.joined(separator: ", ".letters))
    }
}
