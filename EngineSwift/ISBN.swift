/// The ISBNs a book prints of itself, which name it in every edition and however its file is called (Engine/isbn.py).
enum ISBN {
    /// Pages read at each end of a book.
    private static let front = 14, back = 3
    /// A page with more of them lists other books; so does one at the end, sooner.
    private static let most = 6, mostAtBack = 3
    private static let number = Pattern(#"(?<![\d-])(?:97[89][\s\-–‐]?)?(?:\d[\s\-–‐]?){9}[\dXx](?!\d)"#)

    /// Thirteen digits, from either length; nil when the check digit is wrong.
    static func full(_ number: Letters) -> String? {
        let digits = number.compactMap { letter -> Int? in
            if letter == "X" || letter == "x" { return 10 }
            return letter.traits.contains(.decimal) ? letter.properties.numericValue.map { Int($0) } : nil
        }
        // A number in other digits than ours is kept as it is written by Python, and is nobody's ISBN.
        guard number.allSatisfy({ $0.isASCII || !$0.traits.contains(.decimal) }), digits.dropLast().allSatisfy({ $0 < 10 }) else { return nil }
        if digits.count == 13, digits[12] < 10, digits[0] == 9, digits[1] == 7, digits[2] >= 8 {
            return check(digits.prefix(12)) == digits[12] ? digits.map(String.init).joined() : nil
        }
        guard digits.count == 10, digits.enumerated().reduce(0, { $0 + $1.element * (10 - $1.offset) }) % 11 == 0 else { return nil }
        let twelve = [9, 7, 8] + digits.prefix(9)
        return (twelve + [check(twelve[...])]).map(String.init).joined()
    }

    private static func check(_ twelve: ArraySlice<Int>) -> Int {
        (10 - twelve.enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 1 ? 3 : 1) } % 10) % 10
    }

    static func onPage(_ text: Letters, most: Int = most) -> Set<String> {
        // Few pages have the word; the others are not made capital to find out.
        guard text.map({ $0 == "ı" || $0 == "ſ" ? ($0 == "ı" ? "I" : "S") : $0.isASCII && $0.value >= 0x61 && $0.value <= 0x7A ? Unicode.Scalar($0.value - 0x20)! : $0 })
            .holds("ISBN".letters) else { return [] }
        let found = Set(number.all(in: text).compactMap(full))
        return found.count <= most ? found : []
    }

    static func ofBook(_ book: Int64, _ db: Database) throws -> Set<String> {
        let ids = IndexSchema.pages(of: book)
        return try [("ASC", front, most), ("DESC", back, mostAtBack)].reduce(into: []) { found, end in
            let rows = try db.run("SELECT z FROM pages WHERE id BETWEEN ? AND ? ORDER BY id \(end.0) LIMIT ?",
                                  [.integer(ids.lowerBound), .integer(ids.upperBound), .integer(Int64(end.1))])
            for row in rows { found.formUnion(onPage(try IndexedText.letters(row[0]), most: end.2)) }
        }
    }

    /// The ISBNs of all the books, in order.
    static func ofBooks(_ books: [Int64], _ db: Database) throws -> [String] {
        try books.reduce(into: Set<String>()) { $0.formUnion(try ofBook($1, db)) }.sorted()
    }
}

/// The text of a page in the index.
enum IndexedText {
    struct Damaged: Error {}

    static func letters(_ stored: DatabaseValue) throws -> Letters {
        guard case .blob(let packed) = stored else { return [] }
        guard let text = PackedText.unpack(packed) else { throw Damaged() }
        return text.letters
    }
}
