import AppKit
import SwiftUI

/// A book the library lacks, and the passages of the books that cite it.
struct MissingBookView: View {
    @Environment(LibraryModel.self) private var model
    let book: LibraryReport.MissingBook

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(book.title).font(.title2.bold()).textSelection(.enabled)
                Text(book.citationDetails).font(.title3).foregroundStyle(.secondary).textSelection(.enabled)
                HStack {
                    Button("Copy Citation", systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(book.citation, forType: .string)
                    }
                    .buttonStyle(.borderedProminent)
                    Button("I Have It") { model.hideFinding(book.id) }
                    Button("Not Interested") { model.hideFinding(book.id) }
                }
                .controlSize(.small)
                if let copy = model.window.freeCopies[book.id] {
                    Label("There is a free copy: \(copy.title), \(copy.year)", systemImage: "gift").font(.headline)
                    if let scan = copy.scan { FreeBookActions(book: copy, scan: scan) }
                }
                BookshopLinks(book: WindowBook(book))
                Text("Cited by \(book.count) of your books").font(.title3.bold()).padding(.top, 6)
                MentionCards(book: book)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The places where the library's books name a missing one, each opening at its page.
struct MentionCards: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: LibraryReport.MissingBook

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(book.books, id: \.rowid) { mention in
                if let citing = model.booksByID[mention.book] { card(mention, in: citing) }
            }
        }
    }

    private func card(_ mention: LibraryReport.Mention, in citing: Book) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(citing.title).font(.callout.bold()).lineLimit(2)
                Button("p. \(mention.page)") { open(mention, in: citing) }.buttonStyle(.houseLink).font(.callout.bold())
            }
            Text(Snippet(marked: mention.passage).attributed).font(.callout).textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(RoomCard()))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { open(mention, in: citing) }
    }

    /// The reader at the page, with every page of that book that names the title beside it.
    private func open(_ mention: LibraryReport.Mention, in citing: Book) {
        let phrase = "\"\(book.mainTitle.replacing("\"", with: " "))\""
        let target = ReaderTarget(bookID: citing.id, key: citing.key, query: QueryParser.ftsQuery(phrase),
                                  terms: QueryParser.highlightTerms(phrase).map(\.text),
                                  page: mention.page, rowid: mention.rowid, nearest: nil)
        openWindow(id: ReaderTarget.windowID, value: target)
    }
}

extension LibraryReport.MissingBook {
    /// The author and the imprint, for under the title.
    var citationDetails: String {
        let printer = [place, publisher].filter { !$0.isEmpty }.joined(separator: ": ")
        return [author, printer, year].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
