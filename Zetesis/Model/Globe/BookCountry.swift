import Foundation

/// In which country a book was published, as its own pages tell: by its ISBN, and by the towns, the addresses and the
/// words on its title page and the page behind it. Where it was printed says nothing of who published it.
enum BookCountry {
    /// Pages read at each end of a book.
    static let front = 14, back = 3
    private static let titlePages = 8, wordsOfTitlePage = 110
    /// A page that names towns of more countries than this is a list of offices or of shops.
    private static let mostCountries = 5
    private static let enough = 2.0, clearly = 1.4

    /// The country's two letters, or nothing when it cannot be told.
    /// - Parameter name: the title and the author, whose own towns ("Islamic Art in Cairo") say nothing of the publisher.
    static func of(name: String, front: [String], back: [String]) -> String {
        let isbns = front.reduce(into: Set<String>()) { $0.formUnion(ISBN.onPage($1)) }
            .union(back.reduce(into: Set<String>()) { $0.formUnion(ISBN.onPage($1, most: ISBN.mostAtBack)) })
        let groups = Set(isbns.map(PlacesOfPrint.countries(ofGroup:)).filter { !$0.isEmpty })
        // One publisher, whom the figures name.
        let publishers = Set(isbns.compactMap(PlacesOfPrint.publisher(of:)))
        if publishers.count == 1, groups.count == 1, let country = publishers.first { return country }
        let ballot = votes(front, without: Set(named(in: plain(name))))
        guard !groups.isEmpty else { return winner(ballot) }
        let found = winner(ballot.filter { vote in groups.contains { $0.contains(vote.key) } })
        guard found.isEmpty, groups.count == 1, let group = groups.first, group != PlacesOfPrint.english else { return found }
        return group[0]
    }

    private static func winner(_ votes: [String: Double]) -> String {
        let order = votes.sorted { ($0.value, $1.key) > ($1.value, $0.key) }
        guard let best = order.first, best.value >= enough else { return "" }
        return order.count == 1 || best.value >= clearly * order[1].value ? best.key : ""
    }

    private static func votes(_ pages: [String], without own: Set<String>) -> [String: Double] {
        pages.enumerated().reduce(into: [:]) { votes, page in
            let text = plain(page.element)
            let isImprint = imprint.isIn(text)
            guard isImprint || (page.offset < titlePages && text.split(whereSeparator: \.isWhitespace).count <= wordsOfTitlePage) else { return }
            let lines = text.split(whereSeparator: \.isNewline).filter { !others.isIn(String($0)) }.joined(separator: "\n")
            var found = Self.votes(for: named(in: lines).filter { !own.contains($0) })
            guard found.count <= mostCountries else { return }
            if isImprint { for (country, weight) in signs(in: text, own: lines) { found[country, default: 0] += weight } }
            votes.merge(found) { $0 + $1 }
        }
    }

    private static func plain(_ text: String) -> String { text.folding(options: .diacriticInsensitive, locale: nil) }

    /// The towns a text names, in small letters.
    private static func named(in text: String) -> [String] {
        townsPattern.all(in: text).map { $0.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    }

    private static func votes(for towns: [String]) -> [String: Double] {
        let countries = towns.compactMap { known[$0] }
        // The town first named is the publisher's seat, the others are its branches.
        var votes = Dictionary(grouping: countries) { $0 }.mapValues { min(1.5 + 0.5 * Double($0.count), 3) }
        if let first = countries.first { votes[first, default: 0] += 1 }
        return votes
    }

    /// What else an imprint says of its country. `own` is the page without the lines of printers and shops.
    private static func signs(in text: String, own: String) -> [String: Double] {
        let found = [americanPlace.isIn(own) ? ("US", 4) : nil, britishPlace.isIn(own) ? ("GB", 4) : nil,
                     britishAddress.isIn(own) ? ("GB", 3) : nil, americanAddress.isIn(own) ? ("US", 2) : nil,
                     britishCatalogue.isIn(text) ? ("GB", 1.5) : nil, americanCatalogue.isIn(text) ? ("US", 1) : nil,
                     // Who publishes in English prints at home, or far away.
                     americanPrinter.isIn(text) ? ("US", 2) : nil, britishPrinter.isIn(text) ? ("GB", 2) : nil] as [(String, Double)?]
        return found.compactMap(\.self).reduce(into: [:]) { $0[$1.0, default: 0] += $1.1 }
    }

    private static let known = Dictionary(PlacesOfPrint.towns.map { ($0.key.lowercased(), $0.value) }) { first, _ in first }

    /// The towns as names or in capitals, never in small letters; the longest first, so "Cambridge, Mass" is not Cambridge.
    private static let townsPattern: Pattern = {
        let names = PlacesOfPrint.towns.keys.flatMap { Set([$0, $0.uppercased()]) }.sorted { ($0.count, $1) > ($1.count, $0) }
        let words = names.map { name in
            let word = NSRegularExpression.escapedPattern(for: name).replacingOccurrences(of: " ", with: "\\s+")
            return name.unicodeScalars.contains { $0.value >= 0x2E80 } ? word : "(?<![\\p{L}])\(word)(?![\\p{L}])"
        }
        return Pattern(words.joined(separator: "|"))
    }()
}

extension BookCountry {
    /// What is looked for on a page. The patterns are all written here: one that does not hold is a mistake of the program.
    private struct Pattern {
        private let expression: NSRegularExpression

        init(_ pattern: String, options: NSRegularExpression.Options = []) {
            do { expression = try NSRegularExpression(pattern: pattern, options: options) } catch { preconditionFailure("\(pattern): \(error)") }
        }

        func isIn(_ text: String) -> Bool { expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil }

        func all(in text: String) -> [Substring] {
            expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { text[$0] } }
        }
    }

    private static let imprint = Pattern("ISBN|©|\\(c\\) ?[12]|copyright|all rights reserved|first published|published by|verlag|imprint|impressum"
        + "|edition|edizion|editor[ei]|depot legal|出版|発行|видавництво|издательство|εκδοσεις", options: .caseInsensitive)
    /// Lines of those who printed, bound or sold the book, and of where its author lives.
    private static let others = Pattern("print|bound|binding|manufactur|separation|typeset|distribut|composed|reproduction by|translated|born in"
        + "|lives in|university of", options: .caseInsensitive)

    private static let published = "published (?:simultaneously )?in (?:\\d{4} in )?(?:the )?"
    private static let americanPlace = Pattern(published + "(?:United States|U\\. ?S|USA|North America|America)", options: .caseInsensitive)
    private static let britishPlace = Pattern(published + "(?:UK|United Kingdom|Great Britain|England)", options: .caseInsensitive)
    private static let britishAddress = Pattern("\\b[A-Z]{1,2}[0-9][0-9A-Z]? [0-9][A-Z]{2}\\b")
    private static let americanAddress = Pattern("\\b(?:NY|MA|CA|NJ|IL|PA|CT|OH|TX|WA|MN|New York|California|Massachusetts|New Jersey|Illinois),? [0-9]{5}\\b")
    private static let britishCatalogue = Pattern("British Library Catalogu", options: .caseInsensitive)
    private static let americanCatalogue = Pattern("Library of Congress", options: .caseInsensitive)
    private static let americanPrinter = Pattern("(?:printed|manufactured) in (?:the )?(?:United States|U\\. ?S\\. ?A|USA)", options: .caseInsensitive)
    private static let britishPrinter = Pattern("printed in (?:Great Britain|England|the United Kingdom)", options: .caseInsensitive)
}
