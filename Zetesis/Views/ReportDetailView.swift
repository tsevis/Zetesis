import AppKit
import SwiftUI

/// The right column for My Library: what is chosen in the middle one.
struct ReportDetailView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let desk = model.reportDesk
        let shown = model.shownReport
        if desk.tab == .missing, let book = shown.missing.first(where: { $0.id == desk.chosenMissing }) {
            MissingBookView(book: book).id(book.id)
        } else if desk.tab == .duplicates, let group = desk.chosenDuplicates, shown.duplicates.contains(group) {
            DuplicatesView(group: group).id(group)
        } else if desk.tab == .convert {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(desk.toConvert.convertible.count) books in other formats").font(.title2.bold())
                    Text(ConvertCard.explanation(desk.toConvert.convertibleFormats)).foregroundStyle(.secondary)
                    ConvertButton(books: desk.toConvert.convertible)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
        } else {
            ContentUnavailableView("My Library", systemImage: "books.vertical",
                                   description: Text(desk.tab == .missing
                                       ? "Choose a title to see which of your books cite it, and where."
                                       : "Choose a book to see its files side by side."))
        }
    }
}

/// A book the library lacks, and the passages of the books that cite it.
struct MissingBookView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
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
                Text("Cited by \(book.count) of your books").font(.title3.bold()).padding(.top, 6)
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(book.books, id: \.rowid) { mention in
                        if let citing = model.booksByID[mention.book] { card(mention, in: citing) }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func card(_ mention: LibraryReport.Mention, in citing: Book) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(citing.title).font(.callout.bold()).lineLimit(2)
                Button("p. \(mention.page)") { open(mention, in: citing) }.buttonStyle(.link).font(.callout.bold())
            }
            Text(Snippet(marked: mention.passage).attributed).font(.callout).textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(.background.secondary))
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

/// The files of one book side by side. They are only shown: nothing is moved or deleted.
struct DuplicatesView: View {
    @Environment(LibraryModel.self) private var model
    let group: LibraryReport.DuplicateGroup
    private static let columns = [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 14, alignment: .top)]

    var body: some View {
        let books = group.books.compactMap { model.booksByID[$0] }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(books.first?.title ?? "").font(.title2.bold()).textSelection(.enabled)
                Text(group.kind.label).font(.title3).foregroundStyle(.secondary)
                LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 14) {
                    ForEach(books) { CopyCard(book: $0) }
                }
                Button("Not Duplicates") {
                    model.hideFinding(LibraryReport.key(of: group, books: model.booksByID))
                }
                .controlSize(.small)
                Text("Zetesis only shows them. It never deletes or moves a file.").foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One of the copies: its cover, its file, and how to look at it.
struct CopyCard: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book
    @State private var size: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            KeptCover(book: book, size: .full).frame(height: 150).shadow(radius: 2, y: 1)
            Text(book.mainFile ?? book.key).font(.callout.bold()).textSelection(.enabled)
            HStack(spacing: 4) {
                Text("\(book.pages) pages")
                if let size { Text(verbatim: "· \(Int64(size).formatted(.byteCount(style: .file)))") }
            }
            .foregroundStyle(.secondary)
            TopicChip(book: book)
            HStack {
                Button("Read", systemImage: "book") {
                    openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
                }
                if let file {
                    Button("Finder", systemImage: "folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([file])
                    }
                }
            }
            .controlSize(.small)
            .disabled(!model.libraryIsReachable)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(.background.secondary))
        .task(id: book.id) {
            guard let file else { return }
            let found = await Task.detached { try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize }.value
            if !Task.isCancelled { size = found }
        }
    }

    private var file: URL? {
        guard let library = model.library, let path = book.mainFile else { return nil }
        return LibraryLocation.url(path, in: library)
    }
}
