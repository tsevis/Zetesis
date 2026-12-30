/// Whether the library has a book that a catalogue or a bibliography names, however each of the two writes it
/// (Engine/ownership.py). Titles are compared from their beginning up to where they part, then the numbers, then the
/// letters.
struct Ownership {
    /// Where a title may end and its subtitle begin. A comma ends a title only before the words title pages go on with.
    private static let joint = Pattern(#"[:;.(\[]|\s{2,}|\s[-–—]\s|,\s*(?=(?:exhibit|compris|contain|consist|show|illustrat|includ|translat|together|with|being|from|in which|in two|for the use))"#
        + #"|\s(?=translated from\b)"#, ignoresCase: true)
    /// What follows is one part of the work, or one year of it.
    private static let part = Pattern(#"\W*(?:\d|(?:vols?|volume|band|tome?|part|book|no|[ivxl]+)\b)"#, ignoresCase: true)
    private static let series = Pattern(#"\b(?:classics|library|collections?|series|editions?|books|press)\b"#, ignoresCase: true)
    /// Words that say something, for a title to be the same where the author is, or is not, known.
    private static let withAuthor = 2, withoutAuthor = 3
    /// "solidgeometry00bema": the Internet Archive names a scan by its title, its volume (00 where it has none) and author.
    private static let scan = Pattern(#"([a-z]{6,16})(\d\d)([a-z]{3,4})(?:_.*)?"#), scanTitle = 16, noVolume = "00".letters
    private static let kindOfScan = Pattern(#"_(?:bw|text|djvu|\d)$"#)
    /// Letters of a title in the name of a file that is one word, and of the number of a scan.
    private static let shortestCode = 10, shortestNumber = 8
    /// What a letter becomes when its encoding is misread: "medi©Œval".
    private static let damage = Pattern(#"(?<=\w)[^\x00-\x7f]*[©®§¶¤¦¨¬±¿\ufffd][^\x00-\x7f]*(?=\w)"#), lostLetters = #"\w{0,3}"#
    private static let comma = Pattern("[,:]"), article = Pattern(#"^(?:the|an?)\s"#, ignoresCase: true)

    private struct Book { let title: Letters, names: Set<Letters>, hasAuthor: Bool }

    private var whole: [[Letters]: [Book]] = [:], after: [[Letters]: [Book]] = [:], byName: [Letters: [Book]] = [:]
    private var codes: [Letters] = [], scans: [Letters: [(volume: Letters, author: Letters)]] = [:], numbers = Set<Letters>()

    init(_ books: [ShelfBook]) {
        for book in books {
            let own = Book(title: book.title, names: book.names, hasAuthor: !book.author.isEmpty)
            whole[TitleWords.stems(book.title), default: []].append(own)
            for title in Self.named(book) { after[title, default: []].append(own) }
            for name in book.names { byName[name, default: []].append(own) }
            let files = book.files.map { PosixPath.split(PosixPath($0).name).stem.letters }
            for name in Set(files + [book.title]) { keep(name) }
        }
    }

    private static func folded(_ text: Letters) -> Letters { text.folded.lowered }
    private static func letters(_ text: Letters) -> Letters { folded(text).filter { $0.traits.contains(.alphanumeric) } }
    private static func words(_ text: Letters) -> [Letters] { text.split { $0.traits.contains(.space) }.map(Letters.init) }
    /// The letters of a title as codes begin with them: without an article.
    private static func firstLetters(_ title: Letters) -> Letters { letters(article.replacing(in: title.stripped, with: "")) }

    private mutating func keep(_ name: Letters) {
        for word in Self.words(Self.folded(name)) { numbers.formUnion([word, Self.kindOfScan.replacing(in: word, with: "")]) }
        guard Self.words(name).count == 1 else { return }
        if let scan = Self.scan.fullMatch(Self.folded(name)) {
            scans[scan[1]!, default: []].append((scan[2]!, scan[3]!))
        } else {
            codes.append(Self.letters(name))
        }
    }

    /// The title, and what stands before each of its joints; also without "Goethe's" in front.
    private static func beginnings(_ title: Letters, _ surname: Letters) -> Set<[Letters]> {
        let cut = joint.matches(in: title).filter { !part.begins($0.after) }.map(\.before)
        let found = Set(([title] + cut).map(TitleWords.stems))
        guard !surname.isEmpty else { return found }
        return found.union(found.filter { $0.first?.starts(with: surname) ?? false }.map { Array($0.dropFirst()) })
    }

    /// How a file may have the title of its book after something else: its author, or its series.
    private static func named(_ book: ShelfBook) -> Set<[Letters]> {
        let names = Set(TitleWords.of(book.author))
        let after = comma.matches(in: book.title).filter { joint in
            book.author.isEmpty && joint[0] == [","] || !names.isDisjoint(with: TitleWords.of(joint.before)) || series.isIn(joint.before)
        }
        return Set(after.map { TitleWords.stems($0.after) }).subtracting([[]])
    }

    /// The library has a book of this title and author, or the very scan of this number.
    func has(_ title: Letters, by surname: Letters, number: Letters = []) -> Bool {
        hasNumber(number) || hasTitle(title, surname) || hasScan(title, surname, number) || hasCode(title, surname) || hasDamaged(title, surname)
    }

    private func hasNumber(_ number: Letters) -> Bool {
        number.count >= Self.shortestNumber && number.contains { [.decimal, .digit].contains($0.properties.numericType) } && numbers.contains(Self.folded(number))
    }

    private func hasTitle(_ title: Letters, _ surname: Letters) -> Bool {
        let name = Set(TitleWords.of(surname))
        return Self.beginnings(title, surname).contains { beginning in
            let weight = Set(beginning.filter { !TitleWords.common.contains($0) && $0.count > 1 }).count
            guard weight >= Self.withAuthor else { return false }
            let own = whole[beginning] ?? []
            if !name.isEmpty, (own + (after[beginning] ?? [])).contains(where: { name.isSubset(of: $0.names) }) { return true }
            return weight >= Self.withoutAuthor && own.contains { !$0.hasAuthor }
        }
    }

    private func hasScan(_ title: Letters, _ surname: Letters, _ number: Letters) -> Bool {
        let author = Self.letters(surname), volume = Self.scan.fullMatch(Self.folded(number))?[2] ?? Self.noVolume
        return !author.isEmpty && (scans[Letters(Self.firstLetters(title).prefix(Self.scanTitle))] ?? []).contains { own in
            author.starts(with: own.author) && (volume == own.volume || [volume, own.volume].contains(Self.noVolume))
        }
    }

    private func hasCode(_ title: Letters, _ surname: Letters) -> Bool {
        let author = Self.letters(surname), letters = Self.firstLetters(TitleWords.main(title))
        return !author.isEmpty && letters.count >= Self.shortestCode && codes.contains { $0.holds(author) && $0.holds(letters) }
    }

    /// The title but for the letters a catalogue lost.
    private func hasDamaged(_ title: Letters, _ surname: Letters) -> Bool {
        let parts = Self.damage.split(TitleWords.main(title)).map(Self.letters)
        guard parts.count >= 2, let last = TitleWords.of(surname).last else { return false }
        let whole = Pattern(parts.map(Pattern.escaped).joined(separator: Self.lostLetters))
        return (byName[last] ?? []).contains { whole.fullMatch(Self.letters(TitleWords.main($0.title))) != nil }
    }
}
