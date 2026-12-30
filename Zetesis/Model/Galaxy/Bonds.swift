import Foundation
import simd

/// One way two books belong together.
enum Bond: String, CaseIterable, Codable, Sendable {
    /// Their text says alike things.
    case meaning
    /// One person wrote both.
    case author
    /// One names the other in its notes or bibliography.
    case cites
    /// Both cite the same works that the library does not have.
    case sources
    /// They share a tag that few books have.
    case tags
    /// One house published both, by what the books that cite them say.
    case publisher
    /// They are copies or editions of one book.
    case copies
}

/// Two books that belong together, and how much. For a citation the first cites the second.
struct Tie: Hashable, Sendable {
    let from: Int64
    let to: Int64
    let weight: Int
}

/// The books that something joins: an author, a tag, a publisher.
struct Kin: Hashable, Sendable {
    let name: String
    let books: [Int64]
}

/// What ties books together, read from what the index and the report already hold.
enum Bonds {
    struct Person: Hashable, Sendable {
        /// The words of the name in one order, so "Tufte, Edward R." and "Edward Tufte" are one person.
        let key: String
        let name: String
    }

    /// Words that stand where an author should and name nobody.
    private static let nobody: Set<String> = [
        "unknown", "author", "authors", "auth", "anonymous", "anon", "various", "etc", "editor", "editors",
        "ed", "eds", "et", "al", "none", "null", "joint",
    ]
    private static let site = #"[\w-]+\.(sk|com|org|net|io|ru|cc|se|me|info)\b"#
    /// What the catalogues write around a name: "Edited by", "[from old catalog]".
    private static let aroundNames = #"^\s*((edited|published|written|compiled|translated|illustrated|designed|preface|foreword|introduction)\s+)*by\s+|\[from old catalog\]"#
    /// A tag that more books than this share says too little to tie them.
    static let rareTag = 12
    private static let most = 4

    /// NSCache may be asked from any thread, but takes objects only.
    private final class Known {
        let people: [Person]
        init(_ people: [Person]) { self.people = people }
    }
    nonisolated(unsafe) private static let known = NSCache<NSString, Known>()

    /// The people an author field names. Kept: a list asks at every drawing, and the whole library whenever it changes.
    static func people(in author: String) -> [Person] {
        if let known = known.object(forKey: author as NSString) { return known.people }
        let people = read(author)
        known.setObject(Known(people), forKey: author as NSString)
        return people
    }

    /// A site that stamped its downloads is nobody.
    private static func read(_ author: String) -> [Person] {
        guard author.range(of: site, options: [.regularExpression, .caseInsensitive]) == nil else { return [] }
        let chunks = author.replacingOccurrences(of: " and ", with: ";", options: .caseInsensitive)
            .split(whereSeparator: { ";&/".contains($0) }).map(String.init)
        let found = chunks.flatMap { chunk -> [Person] in
            names(in: chunk).compactMap { name in
                let key = words(of: name).sorted().joined(separator: " ")
                return key.isEmpty ? nil : Person(key: key, name: name)
            }
        }
        return found.reduce(into: [Person]()) { kept, person in
            if !kept.contains(where: { $0.key == person.key }) { kept.append(person) }
        }
    }

    /// The names between the commas, which part people and also surnames from first names.
    private static func names(in chunk: String) -> [String] {
        // Library catalogues put "880-01" before a name that they also have in its own script.
        let all = chunk.replacing(/^\s*880-\d+\s+/, with: "").split(separator: ",").map {
            $0.replacingOccurrences(of: aroundNames, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        }
        // The years of a life and what one did for the book are no names.
        let parts = all.filter { !$0.contains(where: \.isNumber) && !words(of: $0).isEmpty || isInitials($0) }
        guard parts.count > 1 else { return parts }
        // "Steven Heller, Louise Fili" and "Pottmann H., Hofer M." are two people; "Heller, Steven" is one.
        let isList = parts.allSatisfy { $0.split(whereSeparator: { !$0.isLetter }).count >= 2 } || parts.allSatisfy(isUnspaced)
        // "Preziosi, Donald, Hitchcock, Louise": surnames and first names take turns.
        return isList ? parts : stride(from: 0, to: parts.count, by: 2).map { parts[$0..<min($0 + 2, parts.count)].joined(separator: ", ") }
    }

    /// "E. R.", the first name of "Tufte, E. R.".
    private static func isInitials(_ part: String) -> Bool {
        let letters = part.split(whereSeparator: { !$0.isLetter })
        return !letters.isEmpty && letters.allSatisfy { $0.count == 1 && $0.first?.isUppercase == true }
    }

    /// Chinese, Japanese and Korean names are written in one piece.
    private static func isUnspaced(_ part: String) -> Bool { part.unicodeScalars.first.map { $0.value >= 0x2E80 } ?? false }

    /// A name's words, without initials, dates and what is not a name.
    private static func words(of name: String) -> [String] {
        fold(name).components(separatedBy: CharacterSet.letters.inverted).filter { $0.count > 1 && !nobody.contains($0) }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
    }

    /// The people who wrote two books or more, each with those books.
    static func byAuthor(_ books: [Book]) -> [Kin] {
        kin(books.flatMap { book in people(in: book.author).map { ($0.key, $0.name, book.id) } }, atMost: .max)
    }

    /// The tags that tie a few books: one that a great many share is a topic, not a tie.
    static func byTag(_ books: [Book], atMost: Int = rareTag) -> [Kin] {
        kin(books.flatMap { book in book.tags.map { (fold($0), $0, book.id) } }, atMost: atMost)
    }

    /// The houses that published two or more of the cited books, however the citations spell them.
    static func byPublisher(_ cited: [LibraryReport.Cited]) -> [Kin] {
        kin(cited.filter { !$0.publisher.isEmpty }.map { entry in
            let key = fold(entry.publisher).replacingOccurrences(of: "&", with: "and")
                .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
            return (key, entry.publisher, entry.book)
        }, atMost: .max)
    }

    /// (key, name as first written, book) gathered by key: the keys of two books or more, by name.
    private static func kin(_ entries: [(key: String, name: String, book: Int64)], atMost: Int) -> [Kin] {
        var names: [String: String] = [:], books: [String: Set<Int64>] = [:]
        for entry in entries where !entry.key.isEmpty {
            if names[entry.key] == nil { names[entry.key] = entry.name }
            books[entry.key, default: []].insert(entry.book)
        }
        return books.filter { (2...atMost).contains($0.value.count) }
            .map { Kin(name: names[$0.key] ?? $0.key, books: $0.value.sorted()) }
            .sorted { ($0.name, $0.books.first ?? 0) < ($1.name, $1.books.first ?? 0) }
    }

    /// Each book with the books that cite it.
    static func citations(_ cited: [LibraryReport.Cited]) -> [Tie] {
        cited.flatMap { entry in entry.by.filter { $0 != entry.book }.map { Tie(from: $0, to: entry.book, weight: 1) } }
    }

    /// Copies of one book, each tied to the next.
    static func copies(_ groups: [LibraryReport.DuplicateGroup]) -> [Tie] {
        groups.flatMap { group in zip(group.books, group.books.dropFirst()).map { Tie(from: $0, to: $1, weight: 1) } }
    }

    /// Books that cite `atLeast` of the same missing works, by how many; of a book's ties only its
    /// `perBook` strongest are kept, or one much-cited work would tie everything to everything.
    static func sharedSources(_ missing: [LibraryReport.MissingBook], atLeast: Int = 2, perBook: Int = most) -> [Tie] {
        var shared: [Tie: Int] = [:]
        for work in missing {
            let books = Set(work.books.map(\.book)).sorted()
            for (n, first) in books.enumerated() {
                for second in books[(n + 1)...] { shared[Tie(from: first, to: second, weight: 0), default: 0] += 1 }
            }
        }
        let ties = shared.filter { $0.value >= atLeast }.map { Tie(from: $0.key.from, to: $0.key.to, weight: $0.value) }
            .sorted { ($1.weight, $0.from, $0.to) < ($0.weight, $1.from, $1.to) }
        var kept: [Int64: Int] = [:]
        return ties.filter { tie in
            guard kept[tie.from, default: 0] < perBook || kept[tie.to, default: 0] < perBook else { return false }
            kept[tie.from, default: 0] += 1
            kept[tie.to, default: 0] += 1
            return true
        }
    }

    /// The shortest lines that join a kin's books where they stand: a figure, as stars are joined
    /// into a constellation, not every book to every other.
    static func figure(_ books: [Int64], at place: (Int64) -> SIMD2<Float>?) -> [Tie] {
        let placed = books.sorted().compactMap { book in place(book).map { (book, $0) } }
        guard placed.count > 1 else { return [] }
        // The nearest book already in the figure, for each book still outside it.
        var nearest = placed.map { (from: 0, distance: simd_distance_squared($0.1, placed[0].1)) }
        var outside = Set(1..<placed.count)
        var lines: [Tie] = []
        while let next = outside.min(by: { (nearest[$0].distance, $0) < (nearest[$1].distance, $1) }) {
            outside.remove(next)
            let pair = [placed[nearest[next].from].0, placed[next].0].sorted()
            lines.append(Tie(from: pair[0], to: pair[1], weight: 1))
            for other in outside {
                let distance = simd_distance_squared(placed[other].1, placed[next].1)
                if distance < nearest[other].distance { nearest[other] = (next, distance) }
            }
        }
        return lines
    }
}
