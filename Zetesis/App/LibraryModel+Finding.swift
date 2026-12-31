import Foundation

/// The works that are found on the internet or wanted, held against the library.
extension LibraryModel {
    /// The book of the library that is this work. One of the private collection is not told of while that is locked.
    func ownBook(of work: FoundWork) -> Book? { ownWorks.book(of: work).flatMap { booksByID[$0] } }

    /// How many of the library's books cite it, as far as the report knows; nil when it names it nowhere.
    func citations(of work: FoundWork) -> Int? {
        guard work.kind == .book else { return nil }
        let known = work.asBook.work
        return finding.cited(for: [booksRevision, reportDesk.revision]) { shownReport.missing.map { ($0.id, WindowBook($0).work, $0.count) } }
            .first { $0.id == work.id || $0.work.isSame(as: known) }?.count
    }

    /// What the person wants, wherever it was marked.
    var wants: [Want] { study.record.allWants(marked: markable) }

    /// The works that can be marked in the papers' room.
    var markable: [FoundWork] {
        let answers = study.record.answers
        return (shoots.kept?.shoots ?? []).filter { answers[$0.id] == .wanted }.map { FoundWork($0) }
            + study.catalog.missing.filter { answers[$0.id] == .wanted }.map { FoundWork($0) }
    }

    func want(_ work: FoundWork) { decide(study.record.wanting(work), named: String(localized: "I Want It")) }

    /// Takes it off the list under every name it was marked by.
    func unwant(_ work: FoundWork) { decide(study.record.unwanting(work, marked: markable), named: String(localized: "I Want It")) }

    func isWanted(_ work: FoundWork) -> Bool { wants.contains { $0.work.isExactly(work) } }

    /// Writes the person's word on a wanted work; one that was marked in the papers' room comes to the list with it.
    func note(_ text: String, on want: Want) {
        // It may have left the list while the word was being written.
        guard text != want.note, wants.contains(where: { $0.id == want.id }) else { return }
        decide(study.record.wanting(want.work).noting(text, on: want.id), named: String(localized: "Note"))
    }

    /// Goes to a book of the library, where it stands.
    func goTo(_ book: Book) {
        searchText = ""
        if study.keepsPapersApart && papers.ids.contains(book.id) {
            go(to: .study)
            showPaper(book)
        } else {
            go(to: .all)
            selectedBookIDs = [book.id]
        }
    }

    /// Worked out once for each state of the books and of the papers.
    private var ownWorks: OwnWorks {
        finding.own(for: [booksRevision, study.revision]) {
            let papers = papers
            return OwnWorks(booksByTitle.map { book in
                let isPaper = papers.ids.contains(book.id), label = isPaper ? paperCitation(book) : nil
                return (book.id, FoundWork(id: book.key, kind: isPaper ? .paper : .book, title: label?.title ?? book.title, author: label?.author ?? book.author,
                                           year: label?.year ?? "", doi: OpenAlex.doi(label?.doi ?? ""), source: .library))
            })
        }
    }
}
