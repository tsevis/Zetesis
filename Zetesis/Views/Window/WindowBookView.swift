import SwiftUI

/// Beside the window: the book that was chosen, why it is there, and how to have it.
struct WindowBookView: View {
    @Environment(LibraryModel.self) private var model
    let book: WindowBook

    private enum Part { case citations }

    var body: some View {
        ScrollViewReader { page in
            content.task(id: model.window.isAtCitations) {
                guard model.window.isAtCitations else { return }
                withAnimation(.smooth(duration: 0.25)) { page.scrollTo(Part.citations, anchor: .top) }
                model.window.isAtCitations = false
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(book.title).font(.title2.bold()).textSelection(.enabled)
                if !book.byline.isEmpty { Text(book.byline).font(.title3).foregroundStyle(.secondary).textSelection(.enabled) }
                VStack(alignment: .leading, spacing: 4) {
                    if book.citedBy > 0 { Label("Cited by \(book.citedBy) of your books", systemImage: "quote.opening") }
                    if book.courses > 0 {
                        Label("University courses that assign it: \(book.courses)", systemImage: "graduationcap")
                            .help("Counted by Open Syllabus, mostly in the United States and Britain")
                    }
                }
                .foregroundStyle(.secondary)
                if let scan = book.scan { FreeBookActions(book: book, scan: scan) } else { BookshopLinks(book: book) }
                HStack { RefusalButtons(book: book) }.controlSize(.small)
                if let citation = model.citation(of: book), !citation.books.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Where Your Books Name It").font(.title3.bold())
                        Text("Books of your library that mention this one in their text or bibliography. The page number opens the page.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 6)
                    .id(Part.citations)
                    MentionCards(book: citation)
                }
            }
            .besidePage()
        }
    }
}

/// A scan whose rights have ended: read it there, or bring it home.
struct FreeBookActions: View {
    @Environment(LibraryModel.self) private var model
    let book: WindowBook
    let scan: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button("Download the PDF…", systemImage: "arrow.down.circle") {
                    model.window.startDownload(book, into: model.library)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.window.downloads[book.id]?.isRunning == true)
                if let page = InternetArchive.page(scan) { Link("See It There", destination: page).help("Opens the Internet Archive in your browser") }
            }
            switch model.window.downloads[book.id] {
            case .running(let part):
                HStack {
                    ProgressView(value: part).frame(width: 90)
                    Text("Bringing it from the Internet Archive…").foregroundStyle(.secondary)
                    Button("Stop") { model.window.stopDownload(book) }.controlSize(.small)
                }
            case .done(let file): found(file)
            case .failed(let why): Text(why).foregroundStyle(.red)
            case nil: if let file = model.window.file(of: book) { found(file) }
            }
            Text("Printed long enough ago to be free in the United States. The rules of your country may differ.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func found(_ file: URL) -> some View {
        Button("Show in Finder", systemImage: "checkmark.circle.fill") { NSWorkspace.shared.activateFileViewerSelecting([file]) }.buttonStyle(.houseLink)
    }
}

/// Links that look for a book in bookshops and libraries, in the person's own browser.
struct BookshopLinks: View {
    let book: WindowBook

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Look for It").font(.headline)
            links("On the web", Bookshop.web)
            links("In shops and libraries", Bookshop.shops)
            Text("The links open your browser. Nothing is sent before you click.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func links(_ title: LocalizedStringKey, _ places: [Bookshop]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            // On a narrow page they go on in the next line.
            LabelFlow(spacing: 14, narrowest: 0) {
                ForEach(places) { place in if let address = place.address(of: book) { Link(place.name, destination: address).lineLimit(1) } }
            }
        }
    }
}
