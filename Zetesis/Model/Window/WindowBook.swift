import Foundation

/// A book the library does not have, as the shop window shows it.
struct WindowBook: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let author: String
    let year: String
    /// How many books of the library cite it: why it is in the window.
    var citedBy = 0
    /// How many university courses have it on their list, as Open Syllabus counted them for Open Library.
    var courses = 0
    /// Its number in the Internet Archive, when it can be had for free.
    var scan: String?
    /// The number of its cover in Open Library.
    var cover: Int?

    /// Words that make a title by themselves.
    private static let wholeTitle = 4
    /// Words written short with a full stop, which ends no sentence.
    private static let shortened: Set = ["st", "ste", "mr", "mrs", "ms", "dr", "prof", "vol", "vols", "no", "ed", "etc", "jr", "sr"]

    /// The title without its subtitle.
    var mainTitle: String {
        let head = title.split(whereSeparator: { ":;".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? title
        // Old catalogues part the two with a full stop, which also stands after "Vol" and "St".
        let sentence = head.split(separator: ". ", maxSplits: 1).first.map(String.init) ?? head
        let words = sentence.split(separator: " ")
        guard words.count >= Self.wholeTitle, let last = words.last, !Self.shortened.contains(last.lowercased()) else { return head }
        return sentence
    }

    /// The family name of the first author, which every bookshop understands.
    var surname: String {
        let first = author.split(whereSeparator: { ";&".contains($0) }).first.map(String.init) ?? author
        if let comma = first.firstIndex(of: ",") { return first[..<comma].trimmingCharacters(in: .whitespaces) }
        return first.replacing(" and ", with: "&").split(separator: "&").first?
            .split(separator: " ").last { $0.count > 2 }.map(String.init) ?? first
    }

    /// What tells one work from another, whatever the entry.
    struct Work: Sendable {
        fileprivate let words: Set<String>, name: String, authors: String

        /// The same work in another entry: one author, and every word of one title in the other. A book of several
        /// authors stands under any of them, so there the titles must be the same.
        func isSame(as other: Work) -> Bool {
            guard !words.isEmpty, !other.words.isEmpty else { return false }
            if name == other.name { return words.isSubset(of: other.words) || other.words.isSubset(of: words) }
            guard words == other.words, !name.isEmpty, !other.name.isEmpty else { return false }
            return other.authors.contains(name) || authors.contains(other.name)
        }
    }

    var work: Work { Work(words: Self.titleWords(self), name: Self.plain(surname), authors: Self.plain(author)) }

    func isSameWork(as other: WindowBook) -> Bool { work.isSame(as: other.work) }

    /// Without the author's name, as in "Meggs' History of Graphic Design", and the shortest words.
    private static func titleWords(_ book: WindowBook) -> Set<String> {
        let name = plain(book.surname)
        let words = book.mainTitle.split { !$0.isLetter && !$0.isNumber && !"'’".contains($0) }.map { plain(String($0)) }
        let left = words.filter { word in word.count > 2 && !["the", "and", name, name + "s"].contains(word) }
        return Set(left.map { $0.hasSuffix("s") ? String($0.dropLast()) : $0 })
    }

    var byline: String { [author, year].filter { !$0.isEmpty }.joined(separator: " · ") }

    /// Letters and digits only, to know a title however it is written.
    static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
    }
}

extension WindowBook {
    init(_ missing: LibraryReport.MissingBook) {
        self.init(id: missing.id, title: missing.title, author: missing.author, year: missing.year)
    }
}
