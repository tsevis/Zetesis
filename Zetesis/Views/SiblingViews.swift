import SwiftUI

/// The way to AnaZetesis, in the bar of every room, as Zetesis stands in the bar of AnaZetesis.
struct SiblingButton: View {
    var body: some View {
        Button { AnaZetesis.open() } label: {
            Label { Text(verbatim: "AnaZetesis") } icon: { SiblingIcon() }
        }
        .help("Research over your books with AnaZetesis")
    }
}

/// Sends the search to AnaZetesis as a question.
struct AskButton: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        Button { AnaZetesis.open(Sibling.ask(model.outcome.text)) } label: {
            HStack(spacing: 5) {
                SiblingIcon()
                Text("Ask AnaZetesis")
            }
        }
        .help("AnaZetesis reads your books and answers this")
    }
}

/// Takes books to AnaZetesis, for a question to them alone. Only where the AnaZetesis of this Mac knows how.
struct AskBooksButton: View {
    @Environment(LibraryModel.self) private var model
    let books: [Book]

    static func canAsk(_ count: Int) -> Bool { AnaZetesis.takesBooks && (1...Sibling.mostBooks).contains(count) }

    var body: some View {
        if Self.canAsk(books.count) {
            Button { model.askAbout(books) } label: {
                Label { books.count == 1 ? Text("Ask This Book") : Text("Ask These \(books.count) Books") } icon: { SiblingIcon() }
            }
            .help("AnaZetesis reads only these books and answers your question")
        }
    }
}

/// At the foot of the shelves, while several books are chosen.
struct ChosenFoot: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        Text("\(model.selectedBookIDs.count) Books Selected").fontWeight(.semibold).fixedSize()
        AskBooksButton(books: model.selectedBooks).labelStyle(.titleAndIcon).buttonStyle(.borderedProminent).buttonBorderShape(.capsule).fixedSize()
        Button("Let Them Go") { model.selectedBookIDs = [] }.buttonStyle(.houseLink).fixedSize()
    }
}

/// Of a topic's menu.
struct AskTopicButton: View {
    @Environment(LibraryModel.self) private var model
    let name: String

    var body: some View {
        if AskBooksButton.canAsk(model.count(inTopic: name)) {
            Button { model.askAbout(topic: name) } label: { Label { Text("Ask This Topic") } icon: { SiblingIcon() } }
            Divider()
        }
    }
}

private struct SiblingIcon: View {
    var body: some View {
        if let icon = AnaZetesis.icon { Image(nsImage: icon) } else { Image(systemName: "text.book.closed") }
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
                        .buttonStyle(.houseLink)
                        .help("Open the report in AnaZetesis")
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(RoomCard()))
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
