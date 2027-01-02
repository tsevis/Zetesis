import Foundation

/// A book that AnaZetesis asks to see. When it opens Zetesis for that, the request comes before the books are read.
extension LibraryModel {
    func show(_ request: Sibling.Asked) {
        asked = request
        openAsked()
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
