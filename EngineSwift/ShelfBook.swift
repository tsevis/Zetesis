import CryptoKit
import Foundation


/// A book of the library as the report holds titles against it (load_books in Engine/report.py).
struct ShelfBook {
    let id: Int64, title: Letters, author: Letters, files: [String], pages: Int64
    /// The words of its title in order; of its title and file name; one form of each of these; and of its author and file.
    let titleWords: [Letters], words: Set<Letters>, stems: Set<Letters>, names: Set<Letters>
    fileprivate let stamp: JSONValue

    /// What a file's name gives in place of an author.
    private static let noAuthor = Pattern(#"z-lib|1lib\.|unknown|^\d*$|^etc\.?$"#, ignoresCase: true), lastDigits = Pattern(#"\d+$"#)

    private init(_ row: [DatabaseValue]) {
        func text(_ n: Int) -> Letters { (row[n].string ?? "").letters }
        let key = text(1), given = text(3), author = Self.noAuthor.isIn(given) ? [] : given, both = text(2) + [" "] + key
        (id, title, self.author, pages) = (row[0].integer ?? 0, text(2), author, row[5].integer ?? 0)
        files = (row[4].string.flatMap { try? JSONReader.read(Data($0.utf8)) })?.strings ?? []
        titleWords = TitleWords.of(title)
        let all = TitleWords.of(both), named = TitleWords.of(author + [" "] + key)
        (words, stems) = (Set(all), Set(all.map(TitleWords.stem)))
        // Also the name in "Prusinkiewicz1990_Algorithmic_Beauty".
        names = Set(named + named.map { Self.lastDigits.replacing(in: $0, with: "") }).subtracting([[]])
        stamp = .array([.number(id), .string(row[6].string ?? ""), .letters(title), .letters(author), .strings(files)])
    }

    static func all(_ db: Database) throws -> [ShelfBook] {
        try db.run("SELECT id, key, title, author, files, pages, text_stamp FROM books ORDER BY id").map(ShelfBook.init)
    }

    /// When its text was read.
    var textStamp: String { stamp.array?[1].string ?? "" }

    /// Changes when a book is added, removed, renamed or read again.
    static func stamp(of books: [ShelfBook], versions: [Int64]) -> String {
        Insecure.SHA1.hex(of: JSONWriter.inASCII(.array(versions.map { .number($0) } + books.map(\.stamp))))
    }

    /// The first of its title words are these.
    func begins(with wanted: [Letters]) -> Bool { titleWords.prefix(wanted.count).map(TitleWords.stem) == wanted }
}

/// The library's books, to find which of them a cited title may be (holders, may_be and the_one of Engine/report.py).
struct Bookshelf {
    /// Of a title's words, for a book to be that title.
    private static let mostWords = 0.75
    /// How alike two names are when one is the other with a wrong letter: Anthony, Anthiny.
    private static let misspelt = 0.8
    /// Words; such a title is also an ordinary phrase.
    static let shortTitle = 2
    private static let volume = Pattern(#"[,.]?\s*(?:\b(?:vols?|volume|band|tome?)\b\.?\s*(?:\d+|[ivxl]+)\b|\b\d+(?:st|nd|rd|th) ed\b).*$"#, ignoresCase: true)

    let books: [ShelfBook]
    private var byWord: [Letters: [Int]] = [:]

    init(_ books: [ShelfBook]) {
        self.books = books
        for (n, book) in books.enumerated() { for word in book.stems { byWord[word, default: []].append(n) } }
    }

    /// The title without its volume or edition, and the main title of that.
    static func whole(_ title: Letters) -> Letters { volume.replacing(in: title, with: "") }
    static func bare(_ title: Letters) -> Letters { TitleWords.main(whole(title)) }

    /// The books worth comparing with a title: a book with most of its words has one of its rarest.
    private func candidates(_ title: Letters) -> [ShelfBook] {
        let words = Set(TitleWords.stems(Self.bare(title))).sorted { (byWord[$0]?.count ?? 0, $0) < (byWord[$1]?.count ?? 0, $1) }
        let enough = words.count - Int((Self.mostWords * Double(words.count)).rounded(.up)) + 1
        return Set(words.prefix(enough).flatMap { byWord[$0] ?? [] }).sorted().map { books[$0] }
    }

    private static func names(_ surname: Letters) -> Set<Letters> {
        let words = TitleWords.of(surname)
        return words.isEmpty ? [surname] : Set(words)
    }

    /// The books that may be it: a title's first words and its author are enough to say the library has it.
    private func holders(_ surname: Letters, _ title: Letters) -> [ShelfBook] {
        let wanted = TitleWords.stems(Self.bare(title)), each = Set(wanted), full = Set(TitleWords.stems(title)), name = Self.names(surname)
        return candidates(title).filter { book in
            let shared = each.intersection(book.stems).count
            guard shared == each.count || full.intersection(book.stems).count >= 3 && Double(shared) >= Self.mostWords * Double(each.count) else { return false }
            if name.isSubset(of: book.names) || wanted.count >= 3 && book.begins(with: wanted) { return true }
            if book.author.isEmpty, wanted.count >= 4 || wanted.count >= 2 && Double(shared) >= 0.8 * Double(book.titleWords.count) { return true }
            return wanted.count >= 2 && Set(book.titleWords.map(TitleWords.stem)) == each && Self.isMisspelt(name, book.names)
        }
    }

    private static func isMisspelt(_ name: Set<Letters>, _ names: Set<Letters>) -> Bool {
        name.allSatisfy { one in names.contains { LikeText.ratio(one, $0) >= misspelt } }
    }

    /// The library has it, by title and author, or by title where either has no author.
    func has(_ surname: Letters, _ title: Letters) -> Bool { !holders(surname, title).isEmpty }

    /// The one book a citation names, as the first of its copies; nil where the library cannot tell which. Its author must
    /// be the one cited, where it has one; one of the two whole titles must hold all the words of the other; they must be
    /// the same volume; and a title of a word or two is not a longer one that begins with it.
    func theOne(_ surname: Letters, _ title: Letters, _ copies: BookGroups) -> Int64? {
        let full = Set(TitleWords.of(title)), name = Self.names(surname), volume = Duplicates.numbers(title)
        let sure = holders(surname, title).compactMap { book -> (id: Int64, shared: Int)? in
            let own = book.titleWords.isEmpty ? book.words : Set(book.titleWords)
            guard name.isSubset(of: book.names) || book.author.isEmpty, full.isSubset(of: own) || own.isSubset(of: full),
                  !(own.count <= Self.shortTitle && Self.shortTitle < full.count), Duplicates.numbers(book.title) == volume else { return nil }
            return (book.id, full.intersection(own).count)
        }
        let best = sure.map(\.shared).max() ?? 0, works = Set(sure.filter { $0.shared == best }.map { copies.of($0.id) })
        return works.count == 1 ? works.first : nil
    }
}

/// How alike two words are, as Python's difflib measures it (SequenceMatcher.ratio).
enum LikeText {
    /// In a longer text, letters that are everywhere are left out.
    private static let long = 200

    static func ratio(_ a: Letters, _ b: Letters) -> Double {
        if a.isEmpty && b.isEmpty { return 1 }
        var places: [Unicode.Scalar: [Int]] = [:]
        for (n, letter) in b.enumerated() { places[letter, default: []].append(n) }
        if b.count >= long { places = places.filter { $0.value.count <= b.count / 100 + 1 } }
        return 2 * Double(matching(a, b, places, 0..<a.count, 0..<b.count)) / Double(a.count + b.count)
    }

    /// The letters in the longest piece they share, and in those before it and after it.
    private static func matching(_ a: Letters, _ b: Letters, _ places: [Unicode.Scalar: [Int]], _ x: Range<Int>, _ y: Range<Int>) -> Int {
        var (i, j, size) = (x.lowerBound, y.lowerBound, 0), lengths: [Int: Int] = [:]
        for n in x {
            var new: [Int: Int] = [:]
            for m in places[a[n]] ?? [] where y.contains(m) {
                let length = (lengths[m - 1] ?? 0) + 1
                new[m] = length
                if length > size { (i, j, size) = (n - length + 1, m - length + 1, length) }
            }
            lengths = new
        }
        while i > x.lowerBound, j > y.lowerBound, a[i - 1] == b[j - 1] { (i, j, size) = (i - 1, j - 1, size + 1) }
        while i + size < x.upperBound, j + size < y.upperBound, a[i + size] == b[j + size] { size += 1 }
        guard size > 0 else { return 0 }
        return size + matching(a, b, places, x.lowerBound..<i, y.lowerBound..<j) + matching(a, b, places, (i + size)..<x.upperBound, (j + size)..<y.upperBound)
    }
}
