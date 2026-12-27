import SwiftUI

/// Sends the search to AnaZetesis as a question, or only opens it when nothing is searched.
struct AskButton: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        Button { AnaZetesis.open(model.isQuerying ? Sibling.ask(model.outcome.text) : nil) } label: {
            Label { Text(model.isQuerying ? "Ask AnaZetesis" : "AnaZetesis") } icon: {
                if let icon = AnaZetesis.icon { Image(nsImage: icon) } else { Image(systemName: "text.book.closed") }
            }
        }
        .labelStyle(AskLabelStyle(showsTitle: model.isQuerying))
        .help(model.isQuerying ? "AnaZetesis reads your books and answers this" : "Research over your books with AnaZetesis")
    }
}

private struct AskLabelStyle: LabelStyle {
    let showsTitle: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
            if showsTitle { configuration.title }
        }
    }
}

/// The researches of AnaZetesis that quote this book.
struct QuotedIn: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    @State private var researches: [Sibling.Research] = []

    var body: some View {
        Group {
            if !researches.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Quoted in \(researches.count) researches", systemImage: "quote.opening").font(.callout.bold())
                    ForEach(researches) { research in
                        Button { AnaZetesis.open(Sibling.research(research.folder)) } label: {
                            Text(verbatim: research.title).multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.link)
                        .help("Open the report in AnaZetesis")
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(.background.secondary))
            }
        }
        .task(id: book.id) {
            guard let library = model.library else { return }
            let book = book
            let folders = LibraryFolders.load(for: library)
            researches = await Task.detached { Sibling.researches(Sibling.researches(), quoting: book, library: library, folders: folders) }.value
        }
    }
}
