import SwiftUI

/// Looks for books and papers in the catalogues of the internet, with the words the person writes.
struct FindView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        WorkPage {
            if model.finding.isOnline {
                FindForm()
                results
            } else {
                InternetInvitation(title: "Find books and papers on the internet", text: FindDesk.promise) {
                    Button("Turn On") { model.finding.isOnline = true }.buttonStyle(.borderedProminent)
                }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        let desk = model.finding
        if desk.isLooking {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Asking Open Library and OpenAlex…").foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
        } else if let answer = desk.answer {
            ForEach(answer.troubles, id: \.self) { Label($0, systemImage: "wifi.exclamationmark").font(.callout) }
            if answer.isEmpty && answer.troubles.isEmpty {
                Text("The catalogues know nothing by these words. Open Library has few Greek books.").foregroundStyle(.secondary).padding(.vertical, 8)
            }
            let wanted = model.wants.map { FoundWork.Known($0.work) }
            group("Books", answer.books, wanted)
            group("Papers", answer.papers, wanted)
        }
    }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, _ works: [FoundWork], _ wanted: [FoundWork.Known]) -> some View {
        if !works.isEmpty {
            Text(title).font(.title3.bold()).padding(.top, 8).accessibilityAddTraits(.isHeader)
            ForEach(works) { work in
                let known = FoundWork.Known(work)
                WorkRow(work: work, isWanted: wanted.contains { $0.isExactly(known) }, ownLabel: "You have it:") { EmptyView() }
            }
        }
    }
}

/// The words, and what of a work they are. Nothing goes out before Return or the button.
private struct FindForm: View {
    @Environment(LibraryModel.self) private var model
    @FocusState private var isWriting: Bool

    var body: some View {
        @Bindable var desk = model.finding
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Picker("Look in", selection: $desk.field) {
                    Text("Topic").tag(WorkQuestion.Field.topic)
                    Text("Title").tag(WorkQuestion.Field.title)
                    Text("Author").tag(WorkQuestion.Field.author)
                }
                .labelsHidden().fixedSize()
                TextField("Books and papers to look for", text: $desk.text).textFieldStyle(.roundedBorder).focused($isWriting).onSubmit { desk.look() }
                Button("Find") { desk.look() }.buttonStyle(.borderedProminent).disabled(WorkQuestion(desk.text, in: desk.field).isEmpty)
            }
            Text("These words go to Open Library and OpenAlex when you press Return.").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { isWriting = true }
    }
}

extension FindDesk {
    /// What goes out and what does not, said wherever this is switched on.
    static let promise: LocalizedStringKey =
        "What you write in Find is sent to Open Library and OpenAlex, two open catalogues, when you press Return. Nothing of your library is sent, and searches among your own books stay on your Mac."
}
