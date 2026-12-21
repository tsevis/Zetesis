import SwiftUI

/// The middle column: search results, or the shelf's books when nothing is searched.
struct ResultsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var leaves = LeafDesk()

    var body: some View {
        @Bindable var model = model
        Group {
            if model.engine == nil {
                FirstIndexing()
            } else if model.isQuerying {
                results
            } else if model.shelf == .suggestions {
                SuggestionsView()
            } else if model.isShowingReport {
                ReportView()
            } else {
                List(model.shelfBooks, selection: $model.selectedBookIDs) { book in
                    BookRow(book: book).leafed(book).tag(book.id)
                }
                .contextMenu(forSelectionType: Int64.self) { menu($0) } primaryAction: { read($0) }
            }
        }
        .leafsThrough(leaves)
        // The press that begins a drag selects its row: that alone does not put the card away.
        .onChange(of: model.selectedBookIDs) { _, ids in if ids != leaves.book.map({ [$0.id] }) { leaves.close() } }
        .navigationTitle(model.shelfTitle)
        .navigationSubtitle(model.resultsSubtitle)
    }

    private var results: some View {
        @Bindable var model = model
        let hits = model.visibleHits
        let titles = model.visibleTitleMatches
        return List(selection: $model.selectedBookIDs) {
            if !titles.isEmpty {
                Section("In the title, author or topic · \(titles.count)") {
                    ForEach(titles.prefix(12)) { BookRow(book: $0).leafed($0).tag($0.id) }
                }
            }
            Section("Inside the texts · \(hits.count) books") {
                ForEach(hits) { hit in
                    HitRow(hit: hit, query: model.outcome.query).leafed(hit.book).tag(hit.book.id)
                }
            }
        }
        .contextMenu(forSelectionType: Int64.self) { menu($0) } primaryAction: { read($0) }
        .overlay {
            if hits.isEmpty && titles.isEmpty && !model.isSearching {
                ContentUnavailableView.search(text: model.outcome.text)
            }
        }
    }

    @ViewBuilder
    private func menu(_ ids: Set<Int64>) -> some View {
        if ids.count == 1, let book = ids.first.flatMap({ model.booksByID[$0] }) {
            OpenBookButtons(book: book, read: { read(ids) })
            Divider()
        }
        MoveToTopicMenu(books: ids.compactMap { model.booksByID[$0] })
    }

    /// A double click opens the book here, as it does on the shelves.
    private func read(_ ids: Set<Int64>) {
        guard ids.count == 1, let book = ids.first.flatMap({ model.booksByID[$0] }) else { return }
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}

/// The two ways to open a book, for its menu.
struct OpenBookButtons: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let read: () -> Void

    var body: some View {
        Button("Read", action: read)
        if let pdf = Acrobat.pdf(of: book, in: model.library) {
            Button("Open in Acrobat") { Acrobat.open(pdf) }
        }
    }
}

struct MoveToTopicMenu: View {
    @Environment(LibraryModel.self) private var model
    let books: [Book]

    var body: some View {
        if !books.isEmpty {
            Menu("Move to Topic") {
                ForEach(model.topics, id: \.name) { topic in
                    Button(Topic.displayName(topic.name)) { model.setTopic(topic.name, for: books) }
                }
            }
        }
    }
}

struct BookRow: View {
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(book.title).font(.headline).lineLimit(2)
            HStack(spacing: 6) {
                if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary).lineLimit(1) }
                TopicChip(book: book)
                Spacer(minLength: 0)
                Text("\(book.pages) pp.").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 3)
    }
}

/// A matching book with its number of pages with hits and its two best passages.
struct HitRow: View {
    @Environment(LibraryModel.self) private var model
    let hit: BookHit
    let query: String
    @State private var pages: [PageHit] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(hit.book.title).font(.headline).lineLimit(2)
                Spacer(minLength: 4)
                Text("\(hit.pages)")
                    .font(.caption.monospacedDigit().bold())
                    .padding(.horizontal, 6)
                    .background(Capsule().fill(.quaternary))
                    .help("Pages with matches")
            }
            HStack(spacing: 6) {
                if !hit.book.author.isEmpty {
                    Text(hit.book.author).foregroundStyle(.secondary).lineLimit(1)
                }
                TopicChip(book: hit.book)
            }
            ForEach(pages) { page in
                (Text("p. \(page.page)").foregroundStyle(.secondary) + Text("  ") + Text(page.snippet.attributed))
                    .font(.callout)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, 4)
        .task(id: "\(query)#\(hit.book.id)") {
            pages = await model.bestPages(for: hit.book.id)
        }
    }
}

/// Shown until the first index of a library exists.
struct FirstIndexing: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("First Indexing", systemImage: "text.magnifyingglass")
        } description: {
            if model.updater.isRunning {
                VStack(spacing: 8) {
                    ProgressView()
                    Text(model.updater.phase.label)
                    if model.updater.booksExtracted > 0 {
                        Text("\(model.updater.booksExtracted) books read")
                    }
                    Text("A large library takes a while the first time; after that only new books are read.")
                        .font(.callout)
                }
            } else {
                Text(model.updater.lastError ?? String(localized: "There is no index for this folder yet."))
            }
        } actions: {
            if !model.updater.isRunning {
                Button("Index Now") { model.updater.run(now: true) }
            }
        }
    }
}
