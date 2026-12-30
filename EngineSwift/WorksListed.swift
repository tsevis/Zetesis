/// A work that a paper lists at its end (Engine/references.py). Its title is only a guess, since every journal sets its
/// list in its own way: Papers believes one when several papers agree on it.
struct WorkListed {
    let title: Letters, author: Letters, year: Letters

    /// Letters of a title squeezed; a shorter one is found inside others.
    static let minLetters = 18
    static let heading = Pattern(#"(?im)^[^\w\n]*(?:[\dIVX]+\.?\s+)?(?:references(?: and notes)?|bibliography|literature cited|works cited|"#
        + #"βιβλιογραφία|bibliographie|literatur|literaturverzeichnis|bibliografia|bibliografía)[^\w\n]*$"#)
    /// Of a text whose list has no heading: where it may be.
    private static let tail = 0.35
    private static let maxEntries = 400, entryLength = 30...700
    /// Characters: a heading that comes again within them, over a list, is at the top of the next page.
    private static let maxPage = 15000
    private static let titleWords = 3...30, maxCommas = 3

    private static let numbered = Pattern(#"(?m)^[^\S\n]*(?:-[^\S\n]+)?(?:\[[^\S\n]*[\w+\-]{1,12}[^\S\n]*\]|\d{1,3}\.)\s{1,9}(?=\S)"#)
    private static let named = Pattern(#"(?m)^(?=[^\W\d_][^\n]{4,200}?(?:\n[^\n]{0,120})?\(?"# + Citation.year + #"[a-z]?\)?[.,:])"#)
    private static let quoted = Pattern(#"[“"„«]([^“”"«»]{12,260}?)[,.?!]?[”"»]"#)
    private static let afterYear = Pattern(#"\(?"# + Citation.year + #"[a-z]?\)?[.:,]\s+(.{12,260}?)[.?!](?:\s|$)"#)
    /// After a word, after "Haeberli P.:" and after "(1990)"; not after a colon, which begins a subtitle.
    private static let sentence = Pattern(#"(?<=[^\W\d_]{2}[.?!])\s+|(?<=[^\W\d_]\.:)\s+|(?<=\))[.:]\s+"#)
    /// "Hausner, A. " or "Saito, T., and Takahashi, T. " straight before the title, where the last initial ends no sentence.
    private static let namesFirst = Pattern(#"^(?:[^\W\d_][\w'’\-]{1,24}, (?:[^\W\d_]\.[ \-]?){1,4}(?:, and |, |and |& )?){1,12}(?=[^\W\d_]{2,} )"#)
    private static let initial = Pattern(#"(?<![\w])[^\W\d_]\."#)
    private static let venue = Pattern(#"(?i)^(?:in\b|proc|journal|trans|ieee|acm|vol|pp|pages|university|press|springer|http|doi|arxiv"#
        + #"|computer graphics|lecture notes|international|available|retrieved|technical report|phd|master"#
        + #"|association for|curran|elsevier|routledge|advances in|\w+ (?:conference|symposium|workshop) on)"#)
    private static let publisher = Pattern(#"(?i)\b(?:press|publish\w*|verlag|machinery|inc|co)\b\.?(?:[,)]|\s*$)|, new york$|\bpp\b"#)
    private static let issue = Pattern(#"\d, \d|\(\d{4}\)|https?:"#)
    private static let year = Pattern(#"(?<![\d.])(?:1[89]\d\d|20[0-2]\d)(?![\d.]*\d)"#)
    private static let smallCapitals = Pattern(#"\b([^\W\d_a-z]) ([^\W\d_a-z]{2,})\b"#)

    // MARK: The list

    /// The part of a paper's text that holds its list of works.
    static func list(in text: Letters) -> Letters {
        let found = heading.places(in: text)
        guard var first = found.indices.last else { return text.cut(from: Int(Double(text.count) * (1 - tail))) }
        while first > 0, isList(text.cut(found[first - 1].upperBound, found[first].lowerBound)) { first -= 1 }
        return heading.replacing(in: text.cut(from: found[first].upperBound), with: "")
    }

    /// Whether what stands between two headings is one page of works, most of them with their years.
    private static func isList(_ text: Letters) -> Bool {
        guard text.count <= maxPage else { return false }
        let works = entries(in: text)
        return works.count >= titleWords.lowerBound && 2 * works.count(where: year.isIn) > works.count
    }

    /// The list cut into its works, numbered or by name.
    static func entries(in text: Letters) -> [Letters] {
        let numbered = numbered.places(in: text), starts = (numbered.count >= titleWords.lowerBound ? numbered : named.places(in: text)).map(\.lowerBound)
        let cut = zip(starts, starts.dropFirst() + [text.count]).prefix(maxEntries).map { TitleWords.oneLine(text.cut($0, $1)).stripped }
        return cut.filter { entryLength.contains($0.count) }
    }

    // MARK: An entry

    private static func isTitle(_ text: Letters) -> Bool {
        let words = text.split { $0.traits.contains(.space) }
        guard let first = text.first, titleWords.contains(words.count), !venue.begins(text), !initial.isIn(text), !publisher.isIn(text),
              ![first].isLower, !issue.isIn(text), TitleWords.squeezed(text).count >= minLetters else { return false }
        return words.count { $0.count > 2 && $0.allSatisfy { $0.traits.contains(.letter) } } >= 2
    }

    /// The title and where it begins: between quotation marks, after the year, or the first sentence like one.
    private static func title(in entry: Letters) -> (Letters, at: Int)? {
        for sign in [quoted, afterYear] {
            if let match = sign.search(entry), let title = match[1]?.stripped, isTitle(title) { return (title, match.place(1)!.lowerBound) }
        }
        var at = namesFirst.match(entry)?.end ?? 0
        for sentence in sentence.split(entry.cut(from: at)) {
            at = entry.firstPlace(of: sentence, from: max(at, 0)) ?? -1
            // Names come first, apart by commas; a title seldom has more commas than a list of three.
            if at > 0, isTitle(sentence), sentence.count(where: { $0 == "," }) <= maxCommas { return (sentence.stripped(of: " .,"), at) }
        }
        return nil
    }

    /// The work an entry is about.
    init?(_ entry: Letters) {
        let entry = Self.numbered.replacing(in: entry, atMost: 1) { _ in [] }
        guard let (found, at) = Self.title(in: entry) else { return nil }
        var title = found
        let before = entry.cut(0, at)
        let bare = Pattern(#"\(\)"#).replacing(in: Self.year.replacing(in: before, with: ""), with: "")
        let author = Self.smallCapitals.replacing(in: bare) { $0[1]! + $0[2]! }.stripped(of: " .,:;()“\"„«[]")
        let years = Self.year.all(in: before), all = years.isEmpty ? Self.year.all(in: entry.cut(from: at + title.count)) : years
        // "Fiorentini Roncuzzi I.: Mosaic. Materials, Techniques and History": the title began before the full stop.
        var names = author
        if let colon = author.firstPlace(of: ".: ".letters) {
            names = author.cut(0, colon)
            title = author.cut(from: colon + 3) + ". ".letters + title
        }
        (self.title, self.author, year) = (title, names.holds("http".letters) ? [] : names, all.last ?? [])
    }
}
