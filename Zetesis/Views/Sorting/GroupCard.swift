import SwiftUI

/// Books of one topic that belong together: the words their titles share, and a few of them.
struct GroupCard: View {
    @Environment(LibraryModel.self) private var model
    let group: TopicGroup
    @State private var name = ""
    @State private var isNaming = false
    private static let examples = 3

    var body: some View {
        let books = group.books.compactMap { model.booksByID[$0] }
        VStack(alignment: .leading, spacing: 6) {
            Text(group.words.joined(separator: " · ")).font(.headline)
            Text("\(books.count) books in \(Topic.displayName(group.topic))").foregroundStyle(.secondary)
            ForEach(books.prefix(Self.examples)) { Text($0.title).font(.callout).lineLimit(1) }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    moveButtons(books)
                    Spacer(minLength: 0)
                    otherButtons
                }
                VStack(alignment: .leading, spacing: 4) {
                    moveButtons(books)
                    otherButtons
                }
            }
            .controlSize(.small)
        }
        .padding(.vertical, 6)
        .alert("New Topic", isPresented: $isNaming) {
            TextField("Topic name", text: $name)
            Button("Create") { model.setTopic(name, for: books) }
                .disabled(TopicList.cleaned(name) == nil)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(books.count) books move to it.")
        }
    }

    @ViewBuilder
    private func moveButtons(_ books: [Book]) -> some View {
        Button("New Topic…") {
            name = ""
            isNaming = true
        }
        .fixedSize()
        Menu("Move to Topic") {
            ForEach(model.namedTopics.filter { $0 != group.topic }, id: \.self) { topic in
                Button(topic) { model.setTopic(topic, for: books) }
            }
        }
        .fixedSize()
    }

    private var otherButtons: some View {
        Menu {
            Button("Select the Books") { model.selectedBookIDs = Set(group.books) }
            Button("Not a Topic") { model.dismiss(group) }
        } label: {
            Label("More", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
        }
        .menuIndicator(.hidden)
        .fixedSize()
    }
}
