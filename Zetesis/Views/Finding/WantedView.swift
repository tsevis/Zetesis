import SwiftUI

/// Every work the person wants, wherever it was found.
struct WantedView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let wants = model.wants
        WorkPage {
            ForEach(wants) { want in
                WorkRow(work: want.work, isWanted: true, ownLabel: "In your library now:") { WantNote(want: want) }
            }
            if wants.isEmpty {
                ContentUnavailableView("Nothing on the List Yet", systemImage: "bookmark",
                                       description: Text("Choose I Want It on a book or a paper you do not have, and it waits for you here."))
            }
        }
    }
}

/// A word of the person's own, kept when they leave it.
private struct WantNote: View {
    @Environment(LibraryModel.self) private var model
    let want: Want
    @State private var text = ""
    @FocusState private var isWriting: Bool

    var body: some View {
        TextField("Note", text: $text, axis: .vertical).textFieldStyle(.plain).font(.system(size: 12)).lineLimit(1...4)
            .focused($isWriting)
            .onChange(of: want.note, initial: true) { text = want.note }
            .onChange(of: isWriting) { if !isWriting { keep() } }
            .onSubmit { keep() }
            .onDisappear { keep() }
    }

    private func keep() { model.note(text, on: want) }
}

/// Over the list: taking it elsewhere.
struct WantedTools: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let citations = model.wants.map { PaperCitation($0.work) }
        if !citations.isEmpty {
            Menu("Copy the List", systemImage: "doc.on.doc") {
                Button("As Text") { PaperPasteboard.copy(citations.map(\.text).joined(separator: "\n")) }
                Button("As BibTeX") { PaperPasteboard.copy(PaperCitation.bibtex(citations)) }
            }
        }
    }
}
