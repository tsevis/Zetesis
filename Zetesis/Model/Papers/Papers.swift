import Foundation

/// The library's papers, told from its books: what the engine found, as the person corrected it.
struct Papers: Sendable {
    /// Every paper, by book number.
    let ids: Set<Int64>
    /// Items that may be papers; the person has not said.
    let doubtful: [Int64]
    /// Papers without authors or without a year, which the person has not put right.
    let unlabelled: Set<Int64>
    private let entries: [Int64: PaperCatalog.Entry]
    /// The works of the library, by the title without what copies of a paper spell differently; and who cites each.
    private let names: [Int64: String]
    private let copies: [String: [Int64]]
    private let citing: [String: Set<Int64>]
    private let weights: [String: Int]

    static let none = Papers(catalog: .empty, record: StudyRecord(), books: [:])

    init(catalog: PaperCatalog, record: StudyRecord, books: [Int64: Book]) {
        let read = Dictionary(catalog.papers.map { ($0.book, $0) }) { first, _ in first }
        let labels = record.corrections.isEmpty ? [:] : Dictionary(books.values.compactMap { book in record.corrections[book.key].map { (book.id, $0) } }) { first, _ in first }
        let entries = read.merging(labels.map { ($0.key, PaperCatalog.Entry.corrected(read[$0.key], of: $0.key, $0.value)) }) { $1 }
        self.entries = entries
        let told = Dictionary(books.values.compactMap { book in record.kinds[book.key].map { (book.id, $0) } }) { first, _ in first }
        let sure = catalog.papers.filter { $0.sure && books[$0.book] != nil }.map(\.book)
        let papers = Set(sure).union(told.filter(\.value).keys).subtracting(told.filter { !$0.value }.keys)
        ids = papers
        unlabelled = papers.filter { id in
            guard let book = books[id], entries[id]?.isCorrected != true else { return false }
            let label = PaperCitation(book: book, entry: entries[id])
            return label.author.isEmpty || label.year.isEmpty
        }
        doubtful = catalog.papers.filter { !$0.sure && books[$0.book] != nil && told[$0.book] == nil }.map(\.book)
        let names = entries.mapValues { $0.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter(\.isLetter) }
            .filter { !$0.value.isEmpty }
        let name = { (id: Int64) in Self.name(id, names) }
        let citing = catalog.papers.reduce(into: [String: Set<Int64>]()) { found, entry in
            guard papers.contains(entry.book) else { return }
            for cited in entry.cites where papers.contains(cited) && name(cited) != name(entry.book) { found[name(cited), default: []].insert(entry.book) }
        }
        copies = Dictionary(grouping: papers.sorted(), by: name)
        weights = citing.mapValues { Set($0.map(name)).count }
        (self.names, self.citing) = (names, citing)
    }

    private static func name(_ id: Int64, _ names: [Int64: String]) -> String { names[id] ?? "\(id)" }
    private func name(_ id: Int64) -> String { Self.name(id, names) }

    func entry(_ id: Int64) -> PaperCatalog.Entry? { entries[id] }

    /// Its abstract, from whichever copy it could be read.
    func about(_ id: Int64) -> String { ([id] + copies(of: id)).lazy.compactMap { entries[$0]?.about }.first { !$0.isEmpty } ?? "" }

    /// The papers of the library this one builds on, those most cited in the library first.
    func before(_ id: Int64) -> [Int64] { ranked((entries[id]?.cites ?? []).filter(ids.contains)) }

    /// The papers of the library that build on this one.
    func after(_ id: Int64) -> [Int64] { ranked(citing[name(id)] ?? []) }

    func isBuilding(_ id: Int64, on other: Int64) -> Bool { citing[name(other)]?.contains(id) ?? false }

    /// How many of the library's papers build on this one, each counted once.
    func weight(_ id: Int64) -> Int { weights[name(id)] ?? 0 }

    /// The same paper wherever the library has it, itself among them.
    func copies(of id: Int64) -> [Int64] { copies[name(id)] ?? [id] }

    func isSame(_ one: Int64, _ other: Int64) -> Bool { name(one) == name(other) }

    /// Most built on first. A paper the library has twice is named once.
    func ranked(_ papers: some Collection<Int64>) -> [Int64] {
        var seen: Set<String> = []
        return papers.sorted { (weight($0), $1) > (weight($1), $0) }.filter { seen.insert(name($0)).inserted }
    }
}
