import SwiftUI

/// The middle column for Suggestions: the carts of books that wait for a topic's shelf, groups that could
/// have a topic of their own, books the engine would now file elsewhere, and unsorted books with the
/// likeliest topics for each.
struct SuggestionsView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let suggestions = model.suggestions
        let groups = model.proposedGroups
        let carts = model.carts
        let moves = Dictionary(grouping: suggestions.filter(\.isClear)) { $0.choices.first?.topic ?? "" }
        let unclear = suggestions.filter { !$0.isClear }
        List(selection: $model.selectedBookIDs) {
            if !carts.isEmpty { CartsSection(carts: carts) }
            if !groups.isEmpty {
                Section("Could Be Topics") {
                    ForEach(groups) { GroupCard(group: $0).selectionDisabled() }
                }
            }
            ForEach(moves.keys.sorted { (moves[$0]!.count, $1) > (moves[$1]!.count, $0) }, id: \.self) { topic in
                let advice = moves[topic] ?? []
                Section {
                    rows(advice)
                } header: {
                    HStack {
                        Text("Move to \(Topic.displayName(topic)) · \(advice.count)")
                        Spacer()
                        Button("Move All") { model.acceptAll(advice) }
                            .buttonStyle(.link)
                            .help("They stay marked as sorted automatically")
                    }
                }
            }
            if !unclear.isEmpty {
                Section("Which Topic? · \(unclear.count)") { rows(unclear) }
            }
        }
        .overlay {
            if suggestions.isEmpty && groups.isEmpty && carts.isEmpty, let comparing = model.comparing {
                ContentUnavailableView {
                    Label("Comparing books for topics…", systemImage: "lightbulb")
                } description: {
                    VStack(spacing: 8) {
                        ProgressView(value: Double(comparing.done), total: Double(max(comparing.total, 1))).frame(width: 200)
                        Text("Book \(min(comparing.done + 1, comparing.total)) of \(comparing.total)")
                    }
                }
            } else if suggestions.isEmpty && groups.isEmpty && carts.isEmpty {
                ContentUnavailableView("No Suggestions", systemImage: "checkmark.circle",
                                       description: Text("Suggestions appear here as books are added and compared."))
            }
        }
    }

    private func rows(_ advice: [TopicAdvice]) -> some View {
        ForEach(advice) { item in
            if let book = model.booksByID[item.book] {
                SuggestionRow(book: book, advice: item).tag(book.id)
            }
        }
    }
}

/// A book, the topic it has now, and the topics it could have.
struct SuggestionRow: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let advice: TopicAdvice

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(book.title).font(.headline).lineLimit(2)
            HStack(spacing: 6) {
                if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary).lineLimit(1) }
                TopicChip(book: book)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { buttons }
                VStack(alignment: .leading, spacing: 4) { buttons }
            }
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var buttons: some View {
        ForEach(advice.choices.filter { $0.topic != book.topic }, id: \.topic) { choice in
            Button(choice.topic) { model.setTopic(choice.topic, for: book) }
        }
        Button(Topic.isUnsorted(book.topic) ? "Leave Unsorted" : "Keep It Here") { model.keepTopic(of: book) }
            .buttonStyle(.link)
    }
}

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
