import Foundation

/// The new papers: what the catalogue is asked with, and which of its answers are shown.
extension LibraryModel {
    /// The new papers for a topic's course, those the person wants first: not those they said no to, nor what came to
    /// the library since.
    func newPapers(for topic: String) -> [Shoot] {
        let books = papersByKey, owned = ownedWorks, answers = study.record.answers
        let recent = NewShoots.justOut(shoots.kept?.shoots ?? [], thisYear: Calendar.current.component(.year, from: .now), isWanted: isWanted)
        let shown = recent.filter { shoot in
            let from = shoot.from.compactMap { books[$0] }
            return answers[shoot.id] != .no && from.count >= NewShoots.leastTies && from.contains { $0.topic == topic }
                && !owned.titles.contains(NewShoots.plain(shoot.title))
        }
        return shown.filter(isWanted) + shown.filter { !isWanted($0) }
    }

    /// The papers of the library a new one cites, as the list names them.
    func sources(of shoot: Shoot) -> [Book] {
        let books = papersByKey
        return shoot.from.compactMap { books[$0] }
    }

    /// The person asks, or it was long ago that anyone did.
    func lookForShoots(anew: Bool = false) {
        guard study.isReady, anew || shoots.isStale else { return }
        shoots.look(for: seeds, owned: ownedWorks)
    }

    func isWanted(_ shoot: Shoot) -> Bool { study.record.answers[shoot.id] == .wanted }

    func answer(_ shoot: Shoot, _ answer: StudyRecord.Answer?) { say(answer, to: FoundWork(shoot), named: String(localized: "Just Out")) }

    /// Each paper once, with its number from whichever copy carries one.
    private var seeds: [NewShoots.Seed] {
        let papers = papers, allowed = Set(booksForTheInternet.map(\.id))
        return papers.ranked(papers.ids).compactMap { id in
            guard allowed.contains(id), let book = booksByID[id] else { return nil }
            let label = paperCitation(book)
            let number = papers.copies(of: id).lazy.compactMap { papers.entry($0)?.number }.first ?? ""
            return NewShoots.Seed(key: book.key, title: label.title, year: label.year, number: number)
        }
    }

    private var papersByKey: [String: Book] {
        Dictionary(papers.ids.compactMap { booksByID[$0] }.map { ($0.key, $0) }) { first, _ in first }
    }

    /// Worked out once for each state of the books and of the papers.
    private var ownedWorks: NewShoots.Owned {
        shoots.owned(for: [booksRevision, study.revision]) {
            let papers = papers
            let entries = (Array(booksByID.keys) + lockedBooks.map(\.id)).compactMap(papers.entry)
            return NewShoots.Owned(titles: Set(((booksByTitle + lockedBooks).map(\.title) + entries.map(\.title)).map(NewShoots.plain)).subtracting([""]),
                                   numbers: Set(entries.compactMap(\.number)))
        }
    }
}

private extension PaperCatalog.Entry {
    /// Its number as the catalogue has it: arXiv's own are DOIs too.
    var number: String? {
        let doi = OpenAlex.doi(doi)
        return !doi.isEmpty ? doi : arxiv.isEmpty ? nil : "10.48550/arxiv.\(arxiv.lowercased())"
    }
}
