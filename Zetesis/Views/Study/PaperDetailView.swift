import SwiftUI

/// Beside the list: one paper, its plant, and what it is about in its own words.
struct PaperDetailView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book

    @State private var isCorrecting = false

    var body: some View {
        let papers = model.papers
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    Button { read(book) } label: { FirstPage(book: book) }.buttonStyle(.plain).help("Read")
                    VStack(alignment: .leading, spacing: 5) {
                        Text(model.paperTitle(book)).font(.system(size: 19, weight: .semibold, design: .serif)).textSelection(.enabled)
                        let byline = model.paperByline(book)
                        if !byline.isEmpty { Text(byline).foregroundStyle(.secondary).textSelection(.enabled) }
                        Button("Correct the Details…") { isCorrecting = true }.buttonStyle(.houseLink).font(.callout)
                            .popover(isPresented: $isCorrecting, arrowEdge: .leading) { PaperLabelEditor(book: book, citation: model.paperCitation(book)) }
                    }
                }
                actions
                PaperLinks(book: book)
                about(papers.about(book.id))
                LeafThrough(book: book)
                QuotedIn(book: book)
                Divider()
                foot(papers)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { read(book) } label: { Label("Read", systemImage: "book").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
            HStack {
                ReadingMenu(book: book).fixedSize()
                Menu("Cite", systemImage: "quote.opening") { CiteButtons(book: book) }.fixedSize()
            }
        }
    }

    @ViewBuilder
    private func about(_ text: String) -> some View {
        if !text.isEmpty {
            Text("What It Is About").font(.headline).padding(.top, 4)
            Text(verbatim: text).font(.system(size: 14, design: .serif)).lineSpacing(3).textSelection(.enabled)
        }
    }

    private func foot(_ papers: Papers) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TopicChip(book: book)
                Text("\(book.pages) pages").foregroundStyle(.secondary)
                Spacer()
                Button("This Is a Book") { model.call([book], paper: false) }.controlSize(.small)
                    .help("It goes back to the shelves with the books")
            }
            let copies = papers.copies(of: book.id).count
            if copies > 1 { Text("Copies in the library: \(copies)").font(.callout).foregroundStyle(.secondary) }
            if let address = papers.entry(book.id)?.address {
                Link(destination: address) { Label(address.absoluteString, systemImage: "link").lineLimit(1).truncationMode(.middle) }
                    .font(.callout)
                    .help("Opens the paper’s page in your browser")
            }
        }
    }

    private func read(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}

/// Which of the library's papers cite this one, and which it cites.
private struct PaperLinks: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        let citing = books(model.papers.after(book.id)), cited = books(model.papers.before(book.id))
        if !citing.isEmpty || !cited.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                if !citing.isEmpty { SourcesMenu(title: "Your papers that cite it: \(citing.count)", books: citing) }
                if !cited.isEmpty { SourcesMenu(title: "Of your papers, it cites: \(cited.count)", books: cited) }
            }
        }
    }

    private func books(_ ids: [Int64]) -> [Book] { ids.compactMap { model.booksByID[$0] } }
}
