import SwiftUI

/// What can be done with a paper, for every place that shows one.
struct PaperMenu: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let read: () -> Void

    var body: some View {
        OpenBookButtons(book: book, read: read)
        LaterButton(book: book)
        Divider()
        CiteButtons(book: book)
        Divider()
        MoveToTopicMenu(books: [book])
        Button("This Is a Book") { model.call([book], paper: false) }
    }
}

/// Keeps a paper to read later, or no longer.
struct LaterButton: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        let isKept = model.isKeptForLater(book)
        Button(isKept ? "Kept for Later" : "Keep for Later", systemImage: isKept ? "bookmark.fill" : "bookmark") {
            model.keepForLater(book, !isKept)
        }
        .help(isKept ? "Click when you no longer need it there" : "It waits for you under For Later")
    }
}

struct CiteButtons: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        Button("Copy Citation") { PaperPasteboard.copy(model.paperCitation(book).text) }
        Button("Copy as BibTeX") { PaperPasteboard.copy(bibtex: [book], of: model) }
    }
}

@MainActor
enum PaperPasteboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func copy(bibtex books: [Book], of model: LibraryModel) {
        copy(PaperCitation.bibtex(books.map(model.paperCitation).sorted { ($0.author, $0.year) < ($1.author, $1.year) }))
    }
}
