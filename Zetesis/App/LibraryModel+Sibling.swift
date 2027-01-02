import Foundation

/// A book that AnaZetesis asks to see. When it opens Zetesis for that, the request comes before the books are read.
extension LibraryModel {
    func show(_ request: Sibling.Asked) {
        asked = request
        openAsked()
    }

    private static let mostWishes = 50

    /// The work goes on the list with nothing shown, for the person is in AnaZetesis, which looks there whether it came.
    func grant(_ wish: Sibling.Wanted) {
        // One of another library must not take a place.
        guard library.map(wish.isOf) ?? true, !wished.contains(wish), wished.count < Self.mostWishes else { return }
        wished.append(wish)
        grantWishes()
    }

    func grantWishes() {
        guard let library, reportDesk.isReady, !wished.isEmpty else { return }
        let report = shownReport, works = wished.compactMap { $0.find(in: report, library: library) }.map { FoundWork(WindowBook($0)) }
        wished = []
        // What cannot be read is written over only when the person decides something here.
        guard !DecisionStore.standard.unreadable(for: library).contains(.study) else { return }
        let record = works.reduce(study.record) { $0.wanting($1) }
        if record != study.record { decide(record, named: String(localized: "I Want It")) }
    }

    /// Takes books to AnaZetesis, for a question to them alone.
    func askAbout(_ books: [Book], topic: String? = nil) {
        guard let library, let address = Sibling.ask(books: books.map(\.id), topic: topic, in: library) else { return }
        AnaZetesis.open(address)
    }

    func askAbout(topic name: String) { askAbout(booksByTitle.filter { isOn(.topic(name), $0) }, topic: name) }

    func openAsked() {
        guard let request = asked, let library, !booksByID.isEmpty else { return }
        asked = nil
        guard let book = request.find(in: booksByID.values, library: library, folders: LibraryFolders.load(for: library)) else {
            errorMessage = String(localized: "“\(request.shownTitle)” is not in this library.")
            return
        }
        errorMessage = nil
        settingsPage = nil
        guide.isShown = false
        searchText = ""
        shelf = .all
        selectedBookIDs = [book.id]
        if let page = request.page { reading = ReaderTarget(bookID: book.id, key: book.key, query: "", terms: [], page: page, rowid: nil, nearest: nil) }
    }
}
