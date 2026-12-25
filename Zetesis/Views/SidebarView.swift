import SwiftUI

struct SidebarView: View {
    @Environment(LibraryModel.self) private var model
    @State private var newTopic = ""
    @State private var isNamingTopic = false
    /// The topic a dragged book hovers over.
    @State private var dropTarget: String?
    @State private var task: TopicTask?
    @AppStorage("cartShowsFiledByHand") private var cartShowsFiledByHand = false
    /// The topic under the pointer, which shows its menu button in place of its count.
    @State private var hovered: String?

    var body: some View {
        @Bindable var model = model
        List(selection: $model.shelf) {
            Section("Library") {
                row(String(localized: "All Books"), systemImage: "books.vertical", shelf: .all)
                row(String(localized: "Recent"), systemImage: "clock", shelf: .recent)
                row(String(localized: "Sorted Automatically"), systemImage: "sparkles", shelf: .unchecked)
                if !model.twins.groups.isEmpty || model.shelf == .duplicates {
                    row(String(localized: "Duplicates"), systemImage: "square.on.square", shelf: .duplicates)
                        .help("Books you have more than once, and which copy to keep")
                }
                row(String(localized: "Galaxy"), systemImage: "moon.stars", shelf: .galaxy)
                    .help("Every book a star, standing by what it says, with what ties the books")
                if model.desk.hasVectors || model.canCompareBooks { suggestionsRow }
                Label("My Library", systemImage: "checklist")
                    .foregroundStyle(.primary)
                    .help("Books your library cites but does not have, and books it has twice")
                    .tag(LibraryModel.Shelf.report)
            }
            Section {
                ForEach(model.topics, id: \.name) { topic in
                    let isDropTarget = dropTarget == topic.name
                    row(Topic.displayName(topic.name), systemImage: isDropTarget ? "folder.fill.badge.plus" : "folder",
                        shelf: .topic(topic.name), showsCount: hovered != topic.name || Topic.isUnsorted(topic.name),
                        waiting: model.isQuerying ? 0 : model.cart(for: topic.name).count)
                        .overlay(alignment: .trailing) { menuButton(topic.name, count: topic.count) }
                        .onHover { isOver in
                            if isOver { hovered = topic.name } else if hovered == topic.name { hovered = nil }
                        }
                        .background {
                            if isDropTarget {
                                RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(0.25)).padding(-4)
                            }
                        }
                        .dropDestination(for: String.self) { items, _ in
                            model.fileDropped(BookDrag.ids(in: items), under: topic.name)
                        } isTargeted: { isOver in
                            if isOver { dropTarget = topic.name } else if dropTarget == topic.name { dropTarget = nil }
                        }
                        .contextMenu { topicMenu(topic.name, count: topic.count) }
                }
            } header: {
                topicsHeader
            }
        }
        .listStyle(.sidebar)
        .sheet(item: $task) { TopicSheet(task: $0) }
        .alert("New Topic", isPresented: $isNamingTopic) {
            TextField("Topic name", text: $newTopic)
            Button("Create") { model.addTopic(newTopic) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("To file books under it, drag them onto it from the list of books.")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                IndexStatus()
                HStack {
                    TsevisMark()
                    Spacer()
                    Button("Settings", systemImage: "gearshape") { model.settingsPage = .library }
                        .buttonStyle(.bordered)
                        .help("Folders, updates, search by meaning and language")
                }
            }
            .padding(10)
            // Opaque, so topics scrolled under the status do not show through its text.
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
        }
    }

    /// There from the start, so it is known to exist; while books are compared it shows how far that is.
    private var suggestionsRow: some View {
        let comparing = model.comparing
        let share = comparing.map { Double($0.done) / Double(max($0.total, 1)) }
        return Label("Suggestions", systemImage: "lightbulb")
            .badge(share.map { Text($0, format: .percent.precision(.fractionLength(0))) }
                ?? (model.suggestionCount > 0 ? Text(model.suggestionCount, format: .number) : nil))
            .foregroundStyle(.primary)
            .tag(LibraryModel.Shelf.suggestions)
    }

    /// The same menu as the right click. Always there and only faded out: removing it when the pointer
    /// moves into the open menu would close that menu.
    @ViewBuilder
    private func menuButton(_ name: String, count: Int) -> some View {
        if !Topic.isUnsorted(name) {
            Menu { topicMenu(name, count: count) } label: {
                Label("More", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .opacity(hovered == name ? 1 : 0)
            .help("Rename, merge or remove this topic")
        }
    }

    @ViewBuilder
    private func topicMenu(_ name: String, count: Int) -> some View {
        if !Topic.isUnsorted(name) {
            Button("Rename…") { task = .rename(name) }
            if count > 0 {
                Menu("Merge Into") {
                    ForEach(model.namedTopics.filter { $0 != name }, id: \.self) { other in
                        Button(other) { task = .merge(name, into: other) }
                    }
                }
                Divider()
                Button("Remove Topic…") { task = .dissolve(name) }
            } else {
                Button("Remove Topic") { model.removeTopic(name) }
            }
            cartMenu(name)
        }
    }

    /// What fills a topic's cart again. Kept here because an empty cart is not on screen to ask.
    @ViewBuilder
    private func cartMenu(_ name: String) -> some View {
        let hasFiledByHand = model.hasFiledByHand(for: name), hasSentBack = model.hasSentBack(from: name)
        if hasFiledByHand || hasSentBack {
            Divider()
            if hasFiledByHand { Toggle("Also Books I Filed Myself", isOn: $cartShowsFiledByHand) }
            if hasSentBack { Button("Bring Back the Books I Sent Away") { model.bringBack(to: name) } }
        }
    }

    private var topicsHeader: some View {
        HStack {
            Text("Topics")
            Spacer()
            Button("New Topic", systemImage: "plus") {
                newTopic = ""
                isNamingTopic = true
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .disabled(model.library == nil)
            .help("New Topic")
        }
    }

    /// `waiting` books stand on the topic's cart.
    private func row(_ title: String, systemImage: String, shelf: LibraryModel.Shelf,
                     showsCount: Bool = true, waiting: Int = 0) -> some View {
        let count = model.count(on: shelf)
        return Label {
            HStack(spacing: 6) {
                Text(title)
                if waiting > 0 { CartMark(count: waiting) }
            }
        } icon: {
            Image(systemName: systemImage)
        }
            .frame(maxWidth: .infinity, alignment: .leading)
            .badge(showsCount ? count : 0)
            .foregroundStyle(model.isQuerying && count == 0 ? .secondary : .primary)
            .tag(shelf)
    }
}

/// What the engine is doing, or when the index was last brought up to date.
struct IndexStatus: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.updater.isRunning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(model.updater.phase.label)
                }
                if model.updater.booksExtracted > 0 {
                    Text("\(model.updater.booksExtracted) books read").foregroundStyle(.secondary)
                }
                if let progress = model.updater.recognition {
                    Text("Scanned book \(progress.done + 1) of \(progress.total)").foregroundStyle(.secondary)
                }
                if let progress = model.updater.describing, progress.done < progress.total {
                    Text("Book \(progress.done + 1) of \(progress.total)").foregroundStyle(.secondary)
                }
            } else if let updated = model.lastUpdated {
                Text("Index: \(updated.formatted(.relative(presentation: .named)))")
                    .foregroundStyle(.secondary)
            }
            if !model.libraryIsReachable {
                Label("The library’s disk is not connected", systemImage: "externaldrive.badge.xmark")
                    .foregroundStyle(.orange)
            }
            if model.updater.greekBooksWaiting > 0 {
                Label("\(model.updater.greekBooksWaiting) Greek books wait for Tesseract", systemImage: "text.viewfinder")
                    .foregroundStyle(.orange)
                Text("To read scanned Greek books, install it in Terminal:").foregroundStyle(.secondary)
                Text(verbatim: "brew install tesseract tesseract-lang")
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
            if let error = model.updater.lastError ?? model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).lineLimit(4)
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
