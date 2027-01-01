import SwiftUI

/// A window on the whole library, to choose books for a shelf: all of it or one topic's books, and a search by title, by
/// author and by what the pages say.
struct LibraryFinder: View {
    @Environment(LibraryModel.self) private var model
    /// The shelf the book is for; what stands there already is not shown.
    let topic: String
    let put: ([Book]) -> Void
    @State private var text = ""
    /// The books clicked so far, in that order. They stay chosen while other words are looked for.
    @State private var chosen: [Book] = []
    /// Whose books are shown; nil for all.
    @State private var place: String?
    /// What was found in the pages, and for which words.
    @State private var pages: (text: String, books: [Int64]) = ("", [])
    @FocusState private var isFocused: Bool

    private static let size = CGSize(width: 620, height: 520)
    private static let tile = 104.0
    /// The pages are asked once the typing rests.
    private static let pause: Duration = .milliseconds(300)

    var body: some View {
        let found = BookFinder.find(text, in: books, pages: pages.text == text ? pages.books : [])
        let isSearching = !text.trimmingCharacters(in: .whitespaces).isEmpty && pages.text != text
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TextField("Title, author or words in the pages", text: $text).textFieldStyle(.roundedBorder).focused($isFocused)
                    .onSubmit { submit(found) }
                if isSearching { ProgressView().controlSize(.small) }
                Picker("Topic", selection: $place) {
                    Text("All Books").tag(String?.none)
                    Divider()
                    ForEach(model.topics.map(\.name).filter { $0 != topic }, id: \.self) { Text(verbatim: Topic.displayName($0)).tag(String?.some($0)) }
                }
                .labelsHidden()
                .frame(width: 190)
            }
            .padding(12)
            Divider()
            if found.named.isEmpty, found.inside.isEmpty, !isSearching {
                ContentUnavailableView.search(text: text)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.tile), spacing: 14, alignment: .top)], spacing: 16) {
                        Section { ForEach(found.named) { tile($0) } }
                        if !found.inside.isEmpty {
                            Section { ForEach(found.inside) { tile($0) } } header: {
                                Text("In Their Pages").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(14)
                }
            }
            Divider()
            ChosenBooks(books: chosen, drop: toggle, clear: { chosen = [] }, put: { put(chosen) })
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onAppear { isFocused = true }
        .task(id: text) { await lookInside() }
    }

    private func tile(_ book: Book) -> some View {
        FinderTile(book: book, isPaper: !model.isShelved(book), isChosen: chosen.contains { $0.id == book.id }) { toggle(book) }
    }

    private func toggle(_ book: Book) {
        chosen = chosen.contains { $0.id == book.id } ? chosen.filter { $0.id != book.id } : chosen + [book]
    }

    /// Return puts up what is chosen; with nothing chosen, the first book found.
    private func submit(_ found: BookFinder.Found) {
        let books = chosen.isEmpty ? [found.named.first ?? found.inside.first].compactMap(\.self) : chosen
        if !books.isEmpty { put(books) }
    }

    /// Papers come after the books: they are of the topic too, but stand in their own room.
    private var books: [Book] {
        let all = model.booksByTitle.filter { $0.topic != topic && (place == nil || $0.topic == place) }
        return all.filter(model.isShelved) + all.filter { !model.isShelved($0) }
    }

    private func lookInside() async {
        let asked = text
        try? await Task.sleep(for: Self.pause)
        guard !Task.isCancelled else { return }
        let books = await model.booksWithPages(about: asked)
        if !Task.isCancelled { pages = (asked, books) }
    }
}

/// The foot of the finder: the books chosen so far, each with a click to leave it out, and the button that puts them up.
private struct ChosenBooks: View {
    let books: [Book]
    let drop: (Book) -> Void, clear: () -> Void, put: () -> Void

    private static let height = 58.0, cover = CGSize(width: 32, height: 42)

    var body: some View {
        HStack(spacing: 10) {
            if books.isEmpty {
                Text("Click the books that belong here.").foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 5) {
                        ForEach(books) { book in
                            Button { drop(book) } label: {
                                KeptCover(book: book, size: .tile).frame(width: Self.cover.width, height: Self.cover.height).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Leave out “\(book.title)”")
                            .accessibilityLabel("Leave out “\(book.title)”")
                        }
                    }
                }
                .scrollIndicators(.never)
                .defaultScrollAnchor(.trailing, for: .sizeChanges)
                Button("Clear", action: clear).fixedSize()
                Button("Put \(books.count) Books on the Shelf", action: put).buttonStyle(.borderedProminent).fixedSize()
            }
        }
        .padding(.horizontal, 14)
        .frame(height: Self.height)
    }
}

/// A book in the finder: its cover, its title, and whose shelf it would leave.
private struct FinderTile: View {
    let book: Book, isPaper: Bool, isChosen: Bool
    let toggle: () -> Void
    @State private var isHovered = false

    private static let cover = 124.0

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 4) {
                KeptCover(book: book, size: .full).frame(maxWidth: .infinity).frame(height: Self.cover, alignment: .bottom)
                    .shadow(color: .black.opacity(0.25), radius: isHovered ? 6 : 2, y: 1)
                    .overlay(alignment: .topTrailing) {
                        if isChosen {
                            Image(systemName: "checkmark.circle.fill").font(.title2).symbolRenderingMode(.palette)
                                .foregroundStyle(.white, House.accent).padding(3).transition(.scale.combined(with: .opacity))
                        }
                    }
                    .scaleEffect(isHovered ? 1.05 : 1, anchor: .bottom)
                Text(verbatim: book.title).font(.caption.weight(.semibold)).lineLimit(2)
                if isPaper { Text("Paper").font(.caption2).foregroundStyle(House.accent) }
                Text(verbatim: Topic.displayName(book.topic)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
            .background(House.accent.opacity(isChosen ? 0.14 : 0), in: .rect(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.snappy(duration: 0.18), value: isHovered)
        .animation(.snappy(duration: 0.18), value: isChosen)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .help(Text(verbatim: [book.title, book.author].filter { !$0.isEmpty }.joined(separator: "\n")))
        .accessibilityLabel(Text(verbatim: [book.title, book.author].filter { !$0.isEmpty }.joined(separator: ", ")))
    }
}
