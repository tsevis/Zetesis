import SwiftUI

/// The right column when several books are selected: how many, and where to file them.
struct SelectionView: View {
    @Environment(LibraryModel.self) private var model
    @State private var newTopic = ""
    @State private var isNamingTopic = false

    var body: some View {
        let books = model.selectedBooks
        ContentUnavailableView {
            Label("\(books.count) Books Selected", systemImage: "books.vertical")
        } description: {
            Text("Choose a topic for them, or drop them in its drawer.")
        } actions: {
            // One under the other: the column is narrow, and wider than it the names are cut.
            VStack(spacing: 8) {
                Menu("Move to Topic") {
                    ForEach(model.topics, id: \.name) { topic in
                        Button(Topic.displayName(topic.name)) { model.setTopic(topic.name, for: books) }
                    }
                    Divider()
                    Button("New Topic…") {
                        newTopic = ""
                        isNamingTopic = true
                    }
                }
                .fixedSize()
                Menu("Move to Language") { LanguageButtons(books: books) }.fixedSize()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { SelectionCart() }
        .alert("New Topic", isPresented: $isNamingTopic) {
            TextField("Topic name", text: $newTopic)
            Button("Set") {
                if let name = TopicList.cleaned(newTopic) { model.setTopic(name, for: books) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
