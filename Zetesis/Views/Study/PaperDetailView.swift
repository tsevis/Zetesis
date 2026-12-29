import SwiftUI

/// Beside the wall: one paper, what it is about in its own words, what it builds on and what builds on it.
struct PaperDetailView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book

    /// Of a long list only the first; the wall has room for all.
    private static let listed = 6

    var body: some View {
        let papers = model.papers
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.paperTitle(book)).font(.system(size: 21, weight: .semibold, design: .serif)).textSelection(.enabled)
                let byline = model.paperByline(book)
                if !byline.isEmpty { Text(byline).foregroundStyle(.secondary).textSelection(.enabled) }
                actions
                LeafThrough(book: book)
                about(papers.about(book.id))
                let before = papers.before(book.id), after = papers.after(book.id)
                ties("Of your papers, it builds on: \(before.count)", before)
                ties("Your papers that build on it: \(after.count)", after, all: .buildingOn(book.id))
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
                LaterButton(book: book)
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

    @ViewBuilder
    private func ties(_ title: LocalizedStringKey, _ ids: [Int64], all place: PaperWall.Place? = nil) -> some View {
        if !ids.isEmpty {
            Divider()
            Text(title).font(.headline)
            ForEach(ids.prefix(place == nil ? ids.count : Self.listed).compactMap { model.booksByID[$0] }) { other in
                Button { model.showPaper(other) } label: { PaperRow(book: other).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .contextMenu { PaperMenu(book: other) { read(other) } }
            }
            if let place, ids.count > Self.listed {
                Button("See All \(ids.count) on the Wall") { model.showPapers(place) }.buttonStyle(.link)
            }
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

/// A paper in a list: its title, and who wrote it when.
struct PaperRow: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.paperTitle(book)).font(.callout.weight(.medium)).lineLimit(2)
            let names = model.paperNames(book)
            if !names.isEmpty { Text(names).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
