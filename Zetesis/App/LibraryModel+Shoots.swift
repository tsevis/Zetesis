import Foundation

/// The new shoots of the papers: what the catalogue is asked with, and which of its answers are shown.
extension LibraryModel {
    /// The new shoots that are shown: not those the person said no to, nor what came to the library since.
    var newShoots: [Shoot] {
        let books = papersByKey, owned = ownedWorks, record = study.record
        return (shoots.kept?.shoots ?? []).filter { shoot in
            let answer = record.answers[shoot.id], from = shoot.from.compactMap { books[$0] }
            return answer != .no && (!study.showsOnlyWanted || answer == .wanted) && from.count >= NewShoots.leastTies
                && !owned.titles.contains(NewShoots.plain(shoot.title))
                && (study.suggestedTopic == nil || from.contains { $0.topic == study.suggestedTopic })
                && PaperList.has(study.find, in: [shoot.title, shoot.byline])
        }
    }

    /// The topics whose papers have new shoots, or cite works that are missing, as the place has it.
    var suggestedTopics: [String] {
        guard study.bench == .shoots else { return topicsOfRoots }
        let books = papersByKey
        let topics = Set((shoots.kept?.shoots ?? []).flatMap(\.from).compactMap { books[$0]?.topic })
        return paperTopics.map(\.name).filter(topics.contains)
    }

    /// The papers a shoot grew from, as the list names them.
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

    func answer(_ shoot: Shoot, _ answer: StudyRecord.Answer?) { say(answer, to: shoot.id, named: String(localized: "New Shoots")) }

    /// Each paper once, with its number from whichever copy carries one.
    private var seeds: [NewShoots.Seed] {
        let papers = papers
        return papers.ranked(papers.ids).compactMap { id in
            guard let book = booksByID[id] else { return nil }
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
            let entries = booksByID.keys.compactMap(papers.entry)
            return NewShoots.Owned(titles: Set((booksByTitle.map(\.title) + entries.map(\.title)).map(NewShoots.plain)).subtracting([""]),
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
