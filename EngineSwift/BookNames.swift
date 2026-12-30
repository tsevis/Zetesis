import Foundation

/// What a book's file is called, taken apart (parse_title_author and norm of Engine/inventory.py).
struct BookName {
    let title: String, author: String

    /// "Title (Author)", with an empty "()" after it or not.
    init(_ stem: String) {
        let whole = Self.withoutEmptyBrackets(stem).stripped
        guard let (title, author) = Self.inBrackets(whole) else { (self.title, self.author) = (whole, ""); return }
        (self.title, self.author) = (title, author)
    }

    private static func withoutEmptyBrackets(_ stem: String) -> String {
        let end = stem.unicodeScalars.reversed().drop(while: \.isPythonSpace)
        guard end.starts(with: ")(".unicodeScalars) else { return stem }
        return String(String.UnicodeScalarView(end.dropFirst(2).drop(while: \.isPythonSpace).reversed()))
    }

    private static func inBrackets(_ text: String) -> (String, String)? {
        let scalars = text.unicodeScalars
        guard scalars.last == ")", let open = scalars.dropLast().lastIndex(where: { $0 == "(" || $0 == ")" }), scalars[open] == "(" else { return nil }
        let title = String(scalars[..<open]).strippedAtEnd
        // The pattern's "." stops at a new line.
        guard !title.isEmpty, !title.unicodeScalars.contains("\n") else { return nil }
        return (title.stripped, String(scalars[scalars.index(after: open)...].dropLast()).stripped)
    }

    /// Letters and digits only, of any script, so names match however they are punctuated.
    static func plain(_ name: String) -> String {
        String(name.precomposedStringWithCanonicalMapping.pythonLowercased.unicodeScalars.filter(\.isPythonAlphanumeric))
    }

    /// False only when both names are known and share no word: "Yee, Chiang" is "Chiang Yee".
    static func isSame(_ a: Set<ExactText>, _ b: Set<ExactText>) -> Bool { a.isEmpty || b.isEmpty || !a.isDisjoint(with: b) }

    static func words(ofAuthor author: String) -> Set<ExactText> { Set(author.folded.pythonLowercased.longWords.map { ExactText($0) }) }
}

private extension String {
    var strippedAtEnd: String {
        guard let last = unicodeScalars.lastIndex(where: { !$0.isPythonSpace }) else { return "" }
        return String(unicodeScalars[...last])
    }
}

/// Book files by what they are called, so that a folder's own is found without going through all of them. Where
/// several would do, it is the one that comes first in the keys (Names in Engine/inventory.py).
struct BookNames {
    private struct Named { let order: Int, key: ExactText, author: Set<ExactText> }

    /// A shorter title says too little to match a folder to a book by.
    private static let minTitle = 6

    private var byName: [ExactText: ExactText] = [:]
    private var byTitle: [ExactText: [Named]] = [:]
    private let titles: [ExactText]

    init(_ keys: [ExactText]) {
        for (order, key) in keys.enumerated() {
            let name = PosixPath(key.string).name, parsed = BookName(name)
            let plain = ExactText(BookName.plain(name))
            if byName[plain] == nil { byName[plain] = key }
            byTitle[ExactText(BookName.plain(parsed.title)), default: []]
                .append(Named(order: order, key: key, author: BookName.words(ofAuthor: parsed.author)))
        }
        titles = byTitle.keys.sorted()
    }

    /// The book a folder of this name belongs to: one of that very name before one of the same title. Different books
    /// share titles ("African Textiles"), so a title counts only when the authors agree.
    func book(of name: String) -> ExactText? {
        if let exact = byName[ExactText(BookName.plain(name))] { return exact }
        let parsed = BookName(name), title = BookName.plain(parsed.title)
        guard title.codePoints >= Self.minTitle else { return nil }
        let author = BookName.words(ofAuthor: parsed.author)
        return byTitle[ExactText(title)]?.first { BookName.isSame($0.author, author) }?.key
    }

    /// The book whose title begins with this plain name, which was cut short.
    func book(beginning start: String) -> ExactText? {
        var low = 0, high = titles.count
        while low < high {
            let middle = (low + high) / 2
            if titles[middle] < ExactText(start) { low = middle + 1 } else { high = middle }
        }
        return titles[low...].prefix { $0.string.begins(with: start) }.compactMap { byTitle[$0]?.first }.min { $0.order < $1.order }?.key
    }
}
