import SwiftUI

/// What a search found, as passages: each book with its cover and its two best pages.
struct PassagesView: View {
    @Environment(LibraryModel.self) private var model

    private static let titlesShown = 12

    var body: some View {
        @Bindable var model = model
        let hits = model.visibleHits, titles = model.visibleTitleMatches
        List(selection: $model.selectedBookIDs) {
            if !titles.isEmpty {
                heading("In the title, author or topic · \(titles.count)")
                ForEach(titles.prefix(Self.titlesShown)) { BookRow(book: $0).tag($0.id).draggable(BookDrag.payload($0.id)) }
            }
            heading("Inside the texts · \(hits.count) books")
            ForEach(hits) { hit in
                HitRow(hit: hit, query: model.outcome.query).tag(hit.book.id)
                    .draggable(BookDrag.payload(hit.book.id))
            }
        }
        .bookList()
        .overlay {
            if hits.isEmpty && titles.isEmpty && !model.isSearching {
                ContentUnavailableView.search(text: model.outcome.text)
            }
        }
    }

    /// A line of the list and not a section's header, which would lie over the books on a white band.
    private func heading(_ text: LocalizedStringKey) -> some View {
        ListHeading(text: text).selectionDisabled()
    }
}

private struct ListHeading: View {
    @Environment(\.listMargin) private var margin
    let text: LocalizedStringKey

    var body: some View {
        Text(text).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.top, 8)
            .padding(.horizontal, margin)
            .listRowSeparator(.hidden)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The two ways to open a book, for its menu.
struct OpenBookButtons: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let read: () -> Void
    /// Where the book can be leafed through as it stands.
    var leaf: (() -> Void)?

    var body: some View {
        Button("Read", action: read)
        if let leaf { Button("Leaf Through", action: leaf) }
        if model.room != .galaxy || model.table.showsGalaxy { Button("Put on the Round Table") { model.putOnTheTable(book) } }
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
    @Environment(\.listMargin) private var margin
    let book: Book

    var body: some View {
        HStack(spacing: 16) {
            KeptCover(book: book, size: .tile).frame(width: HitRow.cover, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.title).font(.headline).lineLimit(2)
                HStack(spacing: 6) {
                    if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary).lineLimit(1) }
                    TopicChip(book: book)
                    Spacer(minLength: 0)
                    Text("\(book.pages) pp.").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, margin)
        .listRowSeparator(.hidden)
    }
}

/// A matching book with its number of pages with hits and its two best passages.
struct HitRow: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.listMargin) private var margin
    let hit: BookHit
    let query: String
    @State private var pages: [PageHit] = []

    static let cover = 62.0

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            KeptCover(book: hit.book, size: .full)
                .frame(width: Self.cover, height: 88, alignment: .top)
                .shadow(color: .black.opacity(0.22), radius: 3, x: 1, y: 2)
            passages
        }
        .padding(.vertical, 10)
        .padding(.horizontal, margin)
        .listRowSeparator(.hidden)
        .task(id: "\(query)#\(hit.book.id)") {
            pages = await model.bestPages(for: hit.book.id)
        }
    }

    private var passages: some View {
        VStack(alignment: .leading, spacing: 5) {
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
                    .lineSpacing(2)
                    .lineLimit(3)
            }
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
