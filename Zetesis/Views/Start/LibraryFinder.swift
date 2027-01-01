import SwiftUI

/// A window on the whole library, to choose books for a shelf: all of it, one topic's books or those of a folder, and a
/// search by title, by author and by what the pages say. A folder may have files the library does not have yet.
struct LibraryFinder: View {
    @Environment(LibraryModel.self) private var model
    /// The shelf the books are for; what stands there already is not shown.
    let topic: String
    let put: ([Book], [URL]) -> Void
    /// Lets the person point at a folder or at files on the Mac.
    let point: () -> Void
    /// Where it is a window of its own, which no click beside it closes.
    let close: (() -> Void)?
    /// What was found in the pages, and for which words.
    @State private var pages: (text: String, books: [Int64]) = ("", [])
    @FocusState private var isFocused: Bool

    private static let size = CGSize(width: 640, height: 540)
    private static let tile = 104.0
    /// The pages are asked once the typing rests.
    private static let pause: Duration = .milliseconds(300)

    private var desk: FinderDesk { model.starts.finder }

    var body: some View {
        @Bindable var desk = desk
        let found = BookFinder.find(desk.text, in: books, pages: pages.text == desk.text ? pages.books : []), files = files
        let isSearching = !desk.text.trimmingCharacters(in: .whitespaces).isEmpty && pages.text != desk.text
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TextField("Title, author or words in the pages", text: $desk.text).textFieldStyle(.roundedBorder).focused($isFocused)
                    .onSubmit { submit(found) }
                if isSearching || desk.isLooking { ProgressView().controlSize(.small) }
                if desk.spot == nil { topics($desk.place) }
                Button("From a Folder…", systemImage: "folder", action: point).fixedSize()
                    .help("Point at a folder or at files anywhere on your Mac, and see the books in it")
            }
            .padding(12)
            if let spot = desk.spot { strip(spot, found.named) }
            Divider()
            if found.named.isEmpty, found.inside.isEmpty, files.isEmpty, !isSearching, !desk.isLooking {
                nothing
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.tile), spacing: 14, alignment: .top)], spacing: 16) {
                        Section { ForEach(found.named) { tile($0) } }
                        if !found.inside.isEmpty {
                            Section { ForEach(found.inside) { tile($0) } } header: { heading("In Their Pages") }
                        }
                        if !files.isEmpty {
                            Section {
                                ForEach(files, id: \.self) { file in FileTile(file: file, isChosen: desk.files.contains(file)) { desk.toggle(file) } }
                            } header: {
                                heading("Not in Your Library Yet", "Those you choose are copied into it. The originals stay where they are.")
                            }
                        }
                    }
                    .padding(14)
                }
            }
            Divider()
            FinderFoot(desk: desk, close: close) { put(desk.books, desk.files) }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onAppear {
            desk.begin(topic)
            isFocused = true
        }
        .task(id: desk.text) { await lookInside() }
    }

    private func topics(_ place: Binding<String?>) -> some View {
        Picker("Topic", selection: place) {
            Text("All Books").tag(String?.none)
            Divider()
            ForEach(model.topics.map(\.name).filter { $0 != topic }, id: \.self) { Text(verbatim: Topic.displayName($0)).tag(String?.some($0)) }
        }
        .labelsHidden()
        .frame(width: 160)
    }

    /// The folder that is shown in place of the library.
    private func strip(_ spot: FinderDesk.Spot, _ named: [Book]) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "folder.fill").foregroundStyle(House.accent)
            Text(verbatim: spot.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
            if spot.found.isCut { Text("Only part of it was looked through: choose a smaller folder.").foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 8)
            if !named.isEmpty { Button("Select All") { desk.choose(named) }.fixedSize() }
            Button("Back to the Whole Library", systemImage: "xmark.circle.fill") { desk.leaveSpot() }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help("Back to the Whole Library")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    private func heading(_ title: LocalizedStringKey, _ note: LocalizedStringKey? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var nothing: some View {
        if !desk.text.isEmpty {
            ContentUnavailableView.search(text: desk.text)
        } else if desk.spot?.found.books.isEmpty == false {
            ContentUnavailableView("The books of this folder are on the shelf already.", systemImage: "books.vertical")
        } else {
            ContentUnavailableView("No books were found there.", systemImage: "folder")
        }
    }

    private func tile(_ book: Book) -> some View {
        FinderTile(book: book, isPaper: model.papers.ids.contains(book.id), isChosen: desk.books.contains { $0.id == book.id }) { desk.toggle(book) }
    }

    /// Return puts up what is chosen; with nothing chosen, the first book found.
    private func submit(_ found: BookFinder.Found) {
        let books = desk.count == 0 ? [found.named.first ?? found.inside.first].compactMap(\.self) : desk.books
        if !books.isEmpty || !desk.files.isEmpty { put(books, desk.files) }
    }

    /// Papers that are kept off the shelves come after the books.
    private var books: [Book] {
        let there = desk.spot.map { Set($0.found.books) }
        let all = model.booksByTitle.filter { book in
            book.topic != topic && (there.map { $0.contains(book.id) } ?? (desk.place == nil || book.topic == desk.place))
        }
        return all.filter(model.isShelved) + all.filter { !model.isShelved($0) }
    }

    private var files: [URL] {
        let words = desk.text.split(whereSeparator: \.isWhitespace)
        return (desk.spot?.found.strangers ?? []).filter { file in words.allSatisfy { file.lastPathComponent.localizedStandardContains($0) } }
    }

    private func lookInside() async {
        let asked = desk.text
        try? await Task.sleep(for: Self.pause)
        guard !Task.isCancelled else { return }
        let books = await model.booksWithPages(about: asked)
        if !Task.isCancelled { pages = (asked, books) }
    }
}
