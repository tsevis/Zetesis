import SwiftUI

/// Every book that the library's own cite and it does not have, a card for each.
struct MissingBooks: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage(MissingBooks.freeOnlyKey) private var showsFreeOnly = false
    static let freeOnlyKey = "windowShowsFreeOnly"

    var body: some View {
        let all = model.shownReport.missing, copies = model.window.copiesLeft
        // With no free ones known there is nothing to choose by.
        let books = showsFreeOnly && !copies.isEmpty ? all.filter { copies[$0.id] != nil } : all
        CardShelves(items: books) { card($0, copy: copies[$0.id]) }
        .overlay { if books.isEmpty { empty } }
        .overlay(alignment: .bottom) { WindowNotices() }
        .task(id: Seeking(isOn: model.window.isOnline && model.window.seeksCopies, books: model.reportDesk.revision)) {
            guard await Passage.isOver() else { return }
            await model.seekFreeCopies()
        }
    }

    private struct Seeking: Equatable {
        let isOn: Bool, books: Int
    }

    private func card(_ book: LibraryReport.MissingBook, copy: WindowBook?) -> some View {
        Button { model.reportDesk.chosenMissing = book.id } label: {
            IndexCard(title: book.mainTitle, byline: [book.author, book.year].filter { !$0.isEmpty }.joined(separator: " · "),
                      mark: "\(book.count)", isFree: copy != nil, isChosen: model.reportDesk.chosenMissing == book.id)
        }
        .buttonStyle(.plain)
        .help("Cited by \(book.count) of your books. Right-click to look for it.")
        .contextMenu {
            WantButton(work: FoundWork(WindowBook(book)))
            Divider()
            WindowBookMenu(book: WindowBook(book), copy: copy)
            Divider()
            Button("I Have It") { model.hideFinding(book.id) }
            Button("Not Interested") { model.hideFinding(book.id) }
        }
    }

    @ViewBuilder
    private var empty: some View {
        if model.reportDesk.isReady {
            ContentUnavailableView("Nothing Is Missing", systemImage: "checkmark.seal")
        } else {
            ContentUnavailableView("Not Ready Yet", systemImage: "books.vertical",
                                   description: Text("The report is made after the next update of the index."))
        }
    }
}

/// Over the cards: which of the books can be had for free.
struct MissingTools: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage(MissingBooks.freeOnlyKey) private var showsFreeOnly = false
    @State private var isAsking = false

    var body: some View {
        let window = model.window, copies = window.copiesLeft
        BroughtButton()
        if window.isOnline && window.seeksCopies {
            if !copies.isEmpty {
                Toggle(isOn: $showsFreeOnly) { Text("Only the Free Ones \(copies.count)") }.toggleStyle(.button)
                    .help("Books whose rights have ended, scanned by libraries for the Internet Archive")
            }
        } else if !model.shownReport.missing.isEmpty {
            Button("Find the Free Ones", systemImage: "gift") { isAsking = true }
                .popover(isPresented: $isAsking, arrowEdge: .bottom) { question }
        }
        HiddenFindingsButton()
    }

    /// Before the titles go out for the first time.
    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Which of These Are Free?").font(.headline)
            Text(WindowDesk.promise)
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Look for Them") {
                (model.window.isOnline, model.window.seeksCopies, isAsking) = (true, true, false)
            }
            .keyboardShortcut(.defaultAction)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(16)
        .frame(width: 320)
    }
}
