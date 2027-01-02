import AppKit
import PDFKit
import QuickLook
import SwiftUI

/// The right column: one book, its files, and every page that matches the search.
struct BookDetailView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book
    @State private var pages: [PageHit] = []
    @State private var isLoading = false
    /// The index did not answer: how many pages there are is not known.
    @State private var isUnread = false
    @State private var preview: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BookHeader(book: book, open: { open(page: 1, rowid: nil) })
                LeafThrough(book: book).id(book.id)
                QuotedIn(book: book)
                Divider()
                if model.isQuerying {
                    hitsList
                } else {
                    Text("Type a word in the search field to see on which pages of this book it appears.")
                        .foregroundStyle(.secondary)
                    SimilarBooks(book: book)
                }
            }
            .besidePage()
        }
        .quickLookPreview($preview)
        .task(id: "\(model.searchGeneration)#\(book.id)") { await load() }
    }

    @ViewBuilder
    private var hitsList: some View {
        HStack {
            Text(foundByMeaningOnly ? "Nearest Pages by Meaning" : "Pages with Matches").font(.title3.bold())
            if isLoading { ProgressView().controlSize(.small) }
            Spacer()
            Text(isUnread ? "–" : "\(pages.count)\(pages.count == SearchEngine.bookPageHitLimit ? "+" : "")")
                .foregroundStyle(.secondary)
        }
        if isUnread { Text("The index could not be read here.").foregroundStyle(.secondary) }
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(pages) { page in
                PageHitCard(page: page, library: model.library, preview: $preview) {
                    open(page: page.page, rowid: page.id)
                }
                .contextMenu { Button("Copy Link to This Page") { OwnAddress.copy(book, page: page.page) } }
            }
        }
    }

    private func load() async {
        guard let engine = model.engine, model.isQuerying else {
            (pages, isUnread) = ([], false)
            return
        }
        isLoading = true
        let found = await model.reading { try await model.pages(of: book.id, limit: nil, engine: engine) }
        guard !Task.isCancelled else { return }  // another book or search took over this view
        (pages, isUnread) = (found ?? [], found == nil)
        isLoading = false
    }

    /// The book is in the results only because its pages are near the search in meaning.
    private var foundByMeaningOnly: Bool {
        model.outcome.hits.contains { $0.book.id == book.id && !$0.matchesWords }
    }

    private func open(page: Int, rowid: Int64?) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: page, rowid: rowid))
    }
}

struct BookHeader: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let open: () -> Void
    @State private var cover: NSImage?
    @State private var newTopic = ""
    @State private var isNamingTopic = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Group {
                if let cover {
                    Image(nsImage: cover).resizable().aspectRatio(contentMode: .fit)
                } else {
                    RoundedRectangle(cornerRadius: 4).fill(.quaternary)
                        .overlay(Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(.tertiary))
                }
            }
            .frame(width: 110, height: 150)
            .shadow(radius: 2, y: 1)
            // Out to any other program, as the file itself.
            .onDrag { file.flatMap(HandedOut.file) ?? NSItemProvider() }
            .contextMenu { Button("Copy Link") { OwnAddress.copy(book) } }

            VStack(alignment: .leading, spacing: 6) {
                Text(book.title).font(.title2.bold()).textSelection(.enabled)
                if !book.author.isEmpty { AuthorLine(author: book.author).font(.title3) }
                // Beside the shelves the column is narrow: the counts go under the topic.
                ViewThatFits(in: .horizontal) {
                    HStack { topicMenu.fixedSize(); languageMenu.fixedSize(); counts }
                    VStack(alignment: .leading, spacing: 4) { HStack { topicMenu.fixedSize(); languageMenu.fixedSize() }; counts }
                    // Here a long name is shortened, and not cut by the window.
                    VStack(alignment: .leading, spacing: 4) { topicMenu; languageMenu; countsInLines }
                }
                if !book.tags.isEmpty {
                    Text(book.tags.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
                }
                ViewThatFits(in: .horizontal) {
                    actions.fixedSize()
                    actions.labelStyle(.iconOnly)
                }
                .padding(.top, 4)
            }
        }
        .task(id: book.id) {
            // The shelves' cover where there is one: a real cover, when the PDF opens with a blank page.
            let kept = await model.covers.picture(book.key, .full).map { NSImage(cgImage: $0, size: .zero) }
            let image = if let kept { kept } else { await Cover.image(for: book, library: model.library) }
            if !Task.isCancelled { cover = image }
        }
        .alert("New Topic", isPresented: $isNamingTopic) {
            TextField("Topic name", text: $newTopic)
            Button("Set") { model.setTopic(newTopic, for: book) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var counts: some View {
        Text(countsText).foregroundStyle(.secondary).fixedSize()
    }

    /// Where the column is too narrow for one line.
    private var countsInLines: some View {
        Text(countsText).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private var countsText: String {
        let images = book.images > 0 ? String(localized: "· \(book.images) images") : ""
        return [String(localized: "\(book.pages) pages"), images].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var topicMenu: some View {
        Menu {
            ForEach(model.topics, id: \.name) { topic in
                Button(Topic.displayName(topic.name)) { model.setTopic(topic.name, for: book) }
            }
            Divider()
            Button("New Topic…") {
                newTopic = ""
                isNamingTopic = true
            }
            if book.autoTopic {
                Button("Correct, Keep It") { model.setTopic(book.topic, for: book) }
            }
        } label: {
            TopicChip(book: book)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .help("Change topic")
    }

    private var languageMenu: some View {
        Menu { LanguageButtons(books: [book]) } label: {
            FilingChip { Text(BookFact.language.name(of: model.languages.code(of: book))).lineLimit(1) }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .help("Change Language")
    }

    private var file: URL? {
        guard let file = book.mainFile, let library = model.library else { return nil }
        return LibraryLocation.url(file, in: library)
    }

    private var actions: some View {
        HStack {
            Button("Read", systemImage: "book", action: open)
                .buttonStyle(.borderedProminent)
                .help("Read")
            if let pdf = Acrobat.pdf(of: book, in: model.library) {
                // With a picture of its own: where only the pictures fit, a name alone leaves an empty button.
                Button { Acrobat.open(pdf) } label: { Label { Text(verbatim: "Acrobat") } icon: { Image(systemName: "doc.richtext") } }
                    .help("Open in Acrobat")
            }
            if let file = book.mainFile, let library = model.library {
                Button("Preview", systemImage: "arrow.up.forward.app") {
                    let url = LibraryLocation.url(file, in: library)
                    show(url, opens: BookOpening.canOpen(file: url))
                }
                .help("Preview")
                Button("Finder", systemImage: "folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([LibraryLocation.url(file, in: library)])
                }
                .help("Finder")
            }
            if let file { ShareLink(item: file).help("Share…") }
            if let folder = book.folder, let library = model.library {
                Button("md Folder", systemImage: "photo.on.rectangle") {
                    let url = LibraryLocation.url(folder, in: library)
                    show(url, opens: BookOpening.canOpen(folder: url))
                }
                .help("md Folder")
            }
        }
        .controlSize(.small)
        .disabled(!model.libraryIsReachable)
    }

    private func show(_ url: URL, opens: Bool) {
        if opens { NSWorkspace.shared.open(url) } else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
}

/// One matching page: its number, the passage, and the page's images.
struct PageHitCard: View {
    let page: PageHit
    let library: URL?
    @Binding var preview: URL?
    let open: () -> Void
    static let thumbnails = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("p. \(page.page)", action: open).buttonStyle(.houseLink).font(.callout.bold())
                if page.source != "pdf" { Text(page.source).font(.caption).foregroundStyle(.tertiary) }
            }
            Text(page.snippet.attributed).font(.callout).textSelection(.enabled)
            if let library, !page.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(page.images.prefix(Self.thumbnails), id: \.self) { rel in
                            let url = LibraryLocation.url(rel, in: library)
                            AsyncImage(url: url) { image in
                                image.resizable().aspectRatio(contentMode: .fit)
                            } placeholder: {
                                Rectangle().fill(.quaternary)
                            }
                            .frame(height: 80)
                            .onTapGesture { preview = url }
                            .accessibilityLabel("Image")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { preview = url }
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(RoomCard()))
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: open)
    }
}

/// The first page of a book's PDF, rendered small and kept for the session.
enum Cover {
    /// By the library's path and the book's key: the numbers of the books start anew in every library.
    @MainActor private static let cache = NSCache<NSString, NSImage>()
    /// Longest side, in pixels: 300 points on a Retina screen.
    nonisolated private static let side = 600

    @MainActor
    static func image(for book: Book, library: URL?) async -> NSImage? {
        guard let pdf = book.mainPDF, let library else { return nil }
        let name = "\(library.path)\n\(book.key)" as NSString
        if let cached = cache.object(forKey: name) { return cached }
        let url = LibraryLocation.url(pdf, in: library)
        let image = await Task.detached(priority: .utility) { () -> NSImage? in
            var drawn: DrawnPage?
            try? PageArtist.standard.pages([1], of: url, side: side) { drawn = $0 }
            return drawn?.image.map { NSImage(cgImage: $0, size: .zero) }
        }.value
        if let image { cache.setObject(image, forKey: name) }
        return image
    }
}
