import SwiftUI

/// The room of what ties the books: a round table with one of them and its company, or all of them as a galaxy.
struct TableRoom: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        @Bindable var table = model.table
        ZStack(alignment: .top) {
            if table.showsGalaxy {
                GalaxyView().transition(.opacity)
            } else {
                RoundTableView().transition(.opacity)
            }
            RoomStrip(places: [RoomPlace("One Book’s Company", false), RoomPlace("Galaxy", true)], place: $table.showsGalaxy) {
                if !table.showsGalaxy { TableTools() }
            }
            .environment(\.colorScheme, table.showsGalaxy ? .dark : scheme)
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.34), value: table.showsGalaxy)
    }

    @Environment(\.colorScheme) private var scheme
}

/// Which book is in the middle: the one before, one that is looked for, or one that comes by chance.
private struct TableTools: View {
    @Environment(LibraryModel.self) private var model
    @State private var isFinding = false

    var body: some View {
        let table = model.table
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                arrow("Previous Book", "chevron.left", "[", isOff: !table.trail.hasBefore, table.goBack)
                arrow("Next Book", "chevron.right", "]", isOff: !table.trail.hasAfter, table.goForward)
            }
            .padding(3)
            .floating()
            Button("Find a Book", systemImage: "magnifyingglass") { isFinding = true }
                .help("Put a book of your choice in the middle")
                .popover(isPresented: $isFinding, arrowEdge: .bottom) { TableFinder(isOpen: $isFinding) }
            Button("Surprise Me", systemImage: "shuffle") { model.surpriseAtTheTable() }
                .help("Put a book with good company in the middle")
        }
        .roomButtons()
    }

    private func arrow(_ name: LocalizedStringKey, _ icon: String, _ key: KeyEquivalent, isOff: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).fontWeight(.semibold).frame(width: 32, height: 26).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .opacity(isOff ? 0.35 : 1)
            .disabled(isOff)
            .keyboardShortcut(key, modifiers: .command)
            .help(name).accessibilityLabel(name)
    }
}

/// Looks for a book by its title or its author.
private struct TableFinder: View {
    @Environment(LibraryModel.self) private var model
    @Binding var isOpen: Bool
    @State private var text = ""
    @FocusState private var isFocused: Bool
    private static let most = 40

    var body: some View {
        let found = found
        VStack(spacing: 0) {
            TextField("Title or author", text: $text).textFieldStyle(.roundedBorder).focused($isFocused).padding(12)
                .onSubmit { if let first = found.first { choose(first) } }
            Divider()
            if found.isEmpty { ContentUnavailableView.search(text: text) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(found) { book in
                        Button { choose(book) } label: { BookRow(book: book).padding(.horizontal, 12).contentShape(Rectangle()) }.buttonStyle(.plain)
                        Divider()
                    }
                }
            }
        }
        .frame(width: 420, height: 380)
        .onAppear { isFocused = true }
    }

    /// Every word of the search stands in the title or in the author.
    private var found: [Book] {
        let words = text.split(separator: " ")
        guard !words.isEmpty else { return Array(model.booksByTitle.prefix(Self.most)) }
        return Array(model.booksByTitle.lazy.filter { book in
            words.allSatisfy { book.title.localizedStandardContains($0) || book.author.localizedStandardContains($0) }
        }.prefix(Self.most))
    }

    private func choose(_ book: Book) {
        model.table.seat(book.id)
        isOpen = false
    }
}
