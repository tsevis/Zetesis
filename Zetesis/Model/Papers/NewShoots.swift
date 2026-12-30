import Foundation

/// A paper the library does not have, which cites several that it has.
struct Shoot: Codable, Identifiable, Hashable, Sendable {
    /// Of its title, so that what was said of it holds when the catalogue numbers it anew.
    let id: String
    /// Its number in the catalogue.
    let work: String
    let title: String
    let authors: [String]
    let year: Int?
    let doi: String, arxiv: String, about: String
    /// The keys of the library's papers it cites.
    let from: [String]

    /// "Kim, Pellacini · 2002"
    var byline: String {
        let people = authors.count > 3 ? String(localized: "\(authors[0]) et al.") : authors.joined(separator: ", ")
        return [people, year.map(String.init) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "Kim, Jigsaw Image Mosaics (2002).pdf"
    var fileName: String {
        PDFName.of(surname: authors.first?.split(separator: " ").last.map(String.init) ?? "", title: title, year: year.map(String.init) ?? "")
    }

    /// Where it can be read of.
    var page: URL? {
        if !arxiv.isEmpty { return ArXiv.page(arxiv) }
        guard !doi.isEmpty else { return URL(string: "https://openalex.org/\(work)") }
        return doi.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "https://doi.org/\($0)") }
    }

    /// With what the catalogue says of it when asked for it alone.
    func filled(from work: OpenAlex.Work) -> Shoot {
        Shoot(id: id, work: self.work, title: title, authors: work.authors, year: year, doi: doi, arxiv: arxiv.isEmpty ? work.arxiv : arxiv,
              about: work.about, from: from)
    }
}

/// Which of the works that cite the library's papers are proposed.
enum NewShoots {
    /// A paper of the library, as the catalogue can be asked about it.
    struct Seed: Sendable, Hashable {
        let key: String, title: String, year: String
        /// Its DOI; empty when it carries none.
        let number: String
    }

    /// What the library has, by plain titles and by numbers.
    struct Owned: Sendable {
        let titles: Set<String>, numbers: Set<String>
    }

    /// One tie alone brought works on the wings of insects.
    static let leastTies = 2
    static let most = OpenAlex.mostWorks
    /// A title of fewer words is many papers' title.
    static let leastWords = 3
    /// A paper and its preprint are not more years apart.
    private static let yearsApart = 2
    private static let notPapers: Set<String> = ["paratext", "peer-review", "erratum", "dataset", "supplementary-materials", "retraction", "grant"]

    /// Without what two catalogues spell differently.
    static func plain(_ title: String) -> String {
        title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
    }

    static func canBeAskedByTitle(_ seed: Seed) -> Bool { words(of: seed.title) >= leastWords }

    private static func words(of title: String) -> Int { title.split(whereSeparator: \.isWhitespace).count }

    /// The same for the versions of one paper: its title or, where that is one word ("Introduction"), its number too.
    private static func name(of work: OpenAlex.Work) -> String {
        let title = plain(work.title)
        return title.isEmpty || words(of: work.title) > 1 ? title : "\(title)/\(work.id)"
    }

    /// The papers of the library that these works are, by the works' ids: by the number, or by the whole title and the year.
    static func known(among works: [OpenAlex.Work], of seeds: [Seed]) -> [String: String] {
        let numbers = Dictionary(seeds.filter { !$0.number.isEmpty }.map { ($0.number, $0.key) }) { first, _ in first }
        let titles = Dictionary(grouping: seeds.filter(canBeAskedByTitle)) { plain($0.title) }
        return works.reduce(into: [:]) { known, work in
            known[work.id] = numbers[work.doi] ?? titles[plain(work.title)]?.first { isClose($0.year, work.year) }?.key
        }
    }

    private static func isClose(_ year: String, _ other: Int?) -> Bool {
        guard let year = Int(year), let other else { return true }
        return abs(year - other) <= yearsApart
    }

    /// Those of the years that are of today, and what the person wants whatever its year: what was found may be of a wider search.
    static func justOut(_ shoots: [Shoot], thisYear: Int, isWanted: (Shoot) -> Bool) -> [Shoot] {
        shoots.filter { isWanted($0) || $0.year.map { $0 >= Course.today(in: thisYear) } == true }
    }

    /// Those that grew from most of the library's papers first, and of these the newest.
    static func chosen(among works: [OpenAlex.Work], known: [String: String], owned: Owned) -> [Shoot] {
        let fit = works.filter { known[$0.id] == nil && !notPapers.contains($0.type) && !owned.numbers.contains($0.doi) }
        let shoots = Dictionary(grouping: fit, by: name).compactMap { name, versions -> Shoot? in
            guard !name.isEmpty, let first = versions.max(by: { ($0.citedBy, $1.id) < ($1.citedBy, $0.id) }), !owned.titles.contains(plain(first.title)) else { return nil }
            let from = Set(versions.flatMap(\.refers).compactMap { known[$0] })
            guard from.count >= leastTies else { return nil }
            return Shoot(id: "shoot/\(name)", work: first.id, title: first.title, authors: first.authors, year: versions.compactMap(\.year).min(),
                         doi: first.doi, arxiv: versions.lazy.map(\.arxiv).first { !$0.isEmpty } ?? "", about: first.about, from: from.sorted())
        }
        return Array(shoots.sorted { ($0.from.count, $0.year ?? 0, $1.id) > ($1.from.count, $1.year ?? 0, $0.id) }.prefix(most))
    }
}
