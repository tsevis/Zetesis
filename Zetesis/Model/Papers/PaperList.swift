import Foundation

/// Which papers are in the list, and in what order.
struct PaperList {
    enum Place: Hashable, Sendable {
        case all, unread
        case tray(StudyRecord.Tray)
        case topic(String)
        /// Those whose authors or year nobody knows, and what may be no paper.
        case unlabelled
        /// The papers whose lists name one.
        case buildingOn(Int64)
    }

    enum Order: String, CaseIterable, Identifiable, Sendable {
        case essential, newest
        var id: Self { self }
    }

    let papers: Papers
    let books: [Int64: Book]
    let record: StudyRecord

    func papers(_ place: Place, _ order: Order, find: String) -> [Int64] {
        let standing = papers.ranked(papers.ids.filter { stands($0, in: place) && isFound($0, by: find) })
        guard order == .newest else { return standing }
        // Of one year, those most built on stay first. A paper without a year comes last.
        let years = standing.map { papers.entry($0)?.year ?? "" }
        return standing.indices.sorted { (years[$0], $1) > (years[$1], $0) }.map { standing[$0] }
    }

    /// The topics that have papers, those with most papers first.
    var topics: [(name: String, count: Int)] {
        Dictionary(grouping: papers.ids.filter { books[$0] != nil }) { books[$0]?.topic ?? "" }
            .map { (name: $0.key, count: papers.ranked($0.value).count) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }
    }

    /// How far one is with a paper, whichever of its copies was read.
    func tray(of id: Int64) -> StudyRecord.Tray? { record.tray(ofAny: papers.copies(of: id).compactMap { books[$0]?.key }) }

    /// Every word of `find` is in one of the texts, whatever its accents.
    static func has(_ find: String, in texts: [String]) -> Bool {
        let words = plain(find).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = plain(texts.joined(separator: "\n"))
        return words.allSatisfy(text.contains)
    }

    private static func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    private func stands(_ id: Int64, in place: Place) -> Bool {
        switch place {
        case .all: true
        case .unread: [nil, .toRead].contains(tray(of: id))
        case .tray(let tray): self.tray(of: id) == tray
        case .unlabelled: papers.unlabelled.contains(id)
        case .topic(let name): books[id]?.topic == name
        case .buildingOn(let other): papers.isBuilding(id, on: other)
        }
    }

    private func isFound(_ id: Int64, by find: String) -> Bool {
        guard !find.isEmpty, let book = books[id] else { return find.isEmpty }
        let paper = PaperCitation(book: book, entry: papers.entry(id))
        return Self.has(find, in: [paper.title, paper.author, paper.year, book.title])
    }
}
