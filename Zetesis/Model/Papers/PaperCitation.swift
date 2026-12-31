import Foundation

/// A paper, or a book that is wanted, as it is cited, in words and in BibTeX.
struct PaperCitation: Sendable {
    let title: String
    let author: String
    let year: String
    let doi: String
    let arxiv: String
    var isbn = "", isBook = false

    init(book: Book, entry: PaperCatalog.Entry?) {
        title = entry.map(\.title).flatMap { $0.isEmpty ? nil : $0 } ?? book.title
        let authors = entry?.isCorrected == true ? [entry?.author ?? ""] : [book.author, entry?.author ?? ""]
        author = authors.first { !$0.isEmpty } ?? ""
        (year, doi, arxiv) = (entry?.year ?? "", entry?.doi ?? "", entry?.arxiv ?? "")
    }

    init(_ work: FoundWork) {
        (title, author, year, doi, arxiv) = (work.title, work.author, work.year, work.doi, work.arxiv)
        (isbn, isBook) = (work.isbn, work.kind == .book)
    }

    /// "Alejo Hausner. Simulating Decorative Mosaics. 2001. https://doi.org/…"
    var text: String {
        let number = !doi.isEmpty ? "https://doi.org/\(doi)" : !arxiv.isEmpty ? "arXiv:\(arxiv)" : isbn.isEmpty ? "" : "ISBN \(isbn)"
        let sentences = [author, title, year].filter { !$0.isEmpty }.map { $0.hasSuffix(".") || $0.hasSuffix("?") ? $0 : $0 + "." }
        return (sentences + [number].filter { !$0.isEmpty }).joined(separator: " ")
    }

    /// "Kim", "Pellacini": enough under a picture.
    var surnames: [String] { people.map(Self.surname) }

    var bibtex: String { Self.bibtex([self]) }

    /// Several papers; two of one author and year get letters, as BibTeX asks for names that differ.
    static func bibtex(_ papers: [PaperCitation]) -> String {
        var used: [String: Int] = [:]
        return papers.map { paper in
            let name = paper.name, seen = used[name, default: 0]
            used[name] = seen + 1
            return paper.record(named: seen == 0 ? name : "\(name)-\(seen + 1)")
        }.joined(separator: "\n\n")
    }

    private func record(named name: String) -> String {
        let fields = [("title", title), ("author", authors), ("year", year), ("doi", doi), ("eprint", arxiv),
                      ("archivePrefix", arxiv.isEmpty ? "" : "arXiv"), ("isbn", isbn)]
        let lines = fields.filter { !$0.1.isEmpty }.map { "  \($0.0) = {\(Self.escaped($0.1))}" }
        return "@\(isBook ? "book" : "article"){\(name),\n\(lines.joined(separator: ",\n"))\n}"
    }

    /// BibTeX parts its authors with "and". A name written "Surname, Name" keeps its comma.
    private var authors: String { people.joined(separator: " and ") }

    private var people: [String] {
        author.split(separator: /\s*(?:;|&|\band\b)\s*/).flatMap { part -> [Substring] in
            // A list cut short leaves an initial at its end.
            let names = part.split(separator: /\s*,\s*/), whole = names.filter { $0.count { $0.isLetter } > 1 }
            return whole.first?.contains(" ") == true && whole.allSatisfy { $0.contains(" ") } ? whole : [part]
        }
        .map { $0.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters.subtracting(["."]))) }
        .filter { !$0.isEmpty }
    }

    private static func surname(_ person: String) -> String {
        String(person.contains(",") ? person.prefix { $0 != "," } : person.split(separator: " ").last ?? "")
    }

    private var name: String {
        let surname = surnames.first ?? ""
        let word = title.split(separator: /\W+/).first { $0.count > 3 } ?? ""
        let plain = "\(surname)\(year)\(word)".folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        let kept = plain.filter { $0.isLetter || $0.isNumber }
        return kept.isEmpty ? "paper" : kept
    }

    private static func escaped(_ text: String) -> String {
        text.filter { !"{}\\".contains($0) }.replacing(/[&%$#_]/) { "\\\($0.output)" }
    }
}
