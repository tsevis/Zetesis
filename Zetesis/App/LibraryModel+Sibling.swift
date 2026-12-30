import Foundation

/// A book that AnaZetesis asks to see. When it opens Zetesis for that, the request comes before the books are read.
extension LibraryModel {
    func show(_ request: Sibling.Asked) {
        asked = request
        openAsked()
    }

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
