import SwiftUI

/// The books of a shelf one under the other, for whoever would rather read titles than spines.
struct BookListView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let books = model.shelfBooks
        ScrollViewReader { scroller in
            List(books, selection: $model.selectedBookIDs) { book in
                BookRow(book: book).tag(book.id).draggable(model.held(book.id))
                    .onAppear { model.covers.want([book.key], shelf: CoverDesk.listShelf(book.id)) }
                    .onDisappear { model.covers.want([], shelf: CoverDesk.listShelf(book.id)) }
            }
            // The book that was chosen on the shelves is in view here as well.
            .onAppear { if let book = model.selectedBook { scroller.scrollTo(book.id, anchor: .center) } }
        }
        .bookList()
        .overlay {
            if books.isEmpty {
                if let topic = model.startingTopic { StartSign(topic: topic) } else { ContentUnavailableView("No Books Here", systemImage: "books.vertical") }
            }
        }
        .lightsSign(of: model.cartTopic)
        .takesFiles()
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                PapersElsewhere()
                NewcomersNote()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let topic = model.startingTopic {
                    StartCart(topic: topic).id(topic)
                } else if let topic = model.cartTopic {
                    TopicCart(topic: topic).id(topic)
                }
                FootBar {
                    if model.selectedBookIDs.count > 1 { ChosenFoot() }
                    Spacer(minLength: 12)
                    SortPicker().pickerStyle(.menu).labelsHidden().fixedSize()
                    ShelvesOrList()
                }
            }
        }
    }
}

/// At the foot of the first room: the books on their shelves, or as a list.
struct ShelvesOrList: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Picker("View", selection: $model.listsBooks) {
            Label("Shelves", systemImage: "books.vertical").help("The books on their shelves").tag(false)
            Label("List", systemImage: "list.bullet").help("The books as a list").tag(true)
        }
        .pickerStyle(.segmented)
        .labelStyle(.iconOnly)
        .labelsHidden()
        .fixedSize()
    }
}

extension EnvironmentValues {
    /// Beside each row of a wide list: the words keep to the middle, the scroll bar to the side.
    /// The rows ask for it themselves, as a List of the Mac takes no content margins.
    @Entry var listMargin = 0.0
}

extension View {
    /// How every list of books looks and what can be done with its rows.
    func bookList() -> some View { modifier(BookListLook()) }
}

private struct BookListLook: ViewModifier {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var width = 0.0

    private static let widest = 860.0

    func body(content: Content) -> some View {
        content
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .contextMenu(forSelectionType: Int64.self) { menu($0) } primaryAction: { read($0) }
            .environment(\.listMargin, max((width - Self.widest) / 2, 0))
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
            .background(RoomTrim())
            .task(id: model.booksRevision) {
                if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
            }
    }

    @ViewBuilder
    private func menu(_ ids: Set<Int64>) -> some View {
        if ids.count == 1, let book = ids.first.flatMap({ model.booksByID[$0] }) {
            OpenBookButtons(book: book, read: { read(ids) })
            AuthorButtons(book: book)
            Divider()
        }
        FilingMenus(books: ids.compactMap { model.booksByID[$0] })
        PaperOrBookButton(books: ids.compactMap { model.booksByID[$0] })
    }

    /// A double click opens the book here, as it does on the shelves.
    private func read(_ ids: Set<Int64>) {
        guard ids.count == 1, let book = ids.first.flatMap({ model.booksByID[$0] }) else { return }
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}
