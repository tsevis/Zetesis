import SwiftUI

/// In Suggestions: every cart that holds books, with a few of them, so the whole library's carts are
/// seen at once.
struct CartsSection: View {
    let carts: [(topic: String, books: [Book])]

    var body: some View {
        Section("On the Carts") {
            ForEach(Array(carts.enumerated()), id: \.element.topic) { index, cart in
                CartRow(topic: cart.topic, books: cart.books, number: index + 1).selectionDisabled()
            }
        }
    }
}

/// One topic's cart as a row: its first books, and the ways to the shelf.
struct CartRow: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    let books: [Book]
    /// Which cart of the list this is, for asking for its covers.
    let number: Int
    private static let shown = 7
    private static let coverHeight = 58.0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                CartGlyph().fill(Color.accentColor).frame(width: 17, height: 15)
                Text(verbatim: "\(Topic.displayName(topic)) · \(books.count)").font(.headline).lineLimit(1)
            }
            HStack(alignment: .bottom, spacing: -4) {
                ForEach(books.prefix(Self.shown)) { book in
                    Button { model.selectedBookIDs = [book.id] } label: {
                        CartCover(book: book, height: Self.coverHeight, isSelected: model.selectedBookIDs.contains(book.id))
                    }
                    .buttonStyle(.plain)
                    .help(book.title)
                    .accessibilityLabel(book.title)
                }
                if books.count > Self.shown {
                    Text(verbatim: "+\(books.count - Self.shown)").font(.callout).foregroundStyle(.secondary).padding(.leading, 12)
                }
            }
            HStack(spacing: 6) {
                Button("Show the Shelf") { model.shelf = .topic(topic) }
                Button("Put All on the Shelf") { model.shelveCart(of: topic) }
                    .help("They stay marked as sorted automatically")
            }
            .controlSize(.small)
        }
        .padding(.vertical, 6)
        .task(id: books.map(\.key)) {
            model.covers.want(books.prefix(Self.shown).map(\.key), shelf: CoverDesk.cartShelf(number))
            if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        }
        .onDisappear { model.covers.want([], shelf: CoverDesk.cartShelf(number)) }
    }
}

/// Under a selection of books: a cart of the books most like them, to add to the selection before
/// it is filed. A topic can be gathered this way from two or three books.
struct SelectionCart: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    /// The books the cart was filled for, and the books found for them.
    @State private var seeds: Set<Int64> = []
    @State private var alike: [Int64] = []
    @State private var pointed: Book?

    var body: some View {
        let books = alike.compactMap { model.booksByID[$0] }.filter { !model.selectedBookIDs.contains($0.id) }
        VStack(spacing: 0) {
            if !books.isEmpty {
                header(books)
                CartTray(books: books, bookHeight: TopicCart.bookHeight, total: total(books)) { book in
                    CartBookView(book: book, height: TopicCart.bookHeight, actions: [add], picked: add.run) { pointed = $0 }
                }
                .background(LinearGradient(colors: ShelfLook(colorScheme).wall, startPoint: .top, endPoint: .bottom))
            }
        }
        .animation(.snappy, value: books.map(\.id))
        .task(id: "\(model.selectedBookIDs.sorted())|\(model.desk.hasVectors)") { await fill() }
    }

    private func header(_ books: [Book]) -> some View {
        HStack(spacing: 8) {
            CartGlyph().fill(Color.accentColor).frame(width: 19, height: 17)
            Text("Books Like These · \(books.count)").fontWeight(.semibold).fixedSize()
            if let pointed { Text(verbatim: pointed.title).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 8)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .frame(height: 34)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    /// A selection that only grew by books taken from the cart keeps its cart: the books under the
    /// pointer would otherwise change places with every one that is added.
    private func fill() async {
        let selected = model.selectedBookIDs
        if !alike.isEmpty, selected.isSuperset(of: seeds), selected.isSubset(of: seeds.union(alike)) { return }
        let found = await model.desk.like(Array(selected))
        guard !Task.isCancelled else { return }
        (seeds, alike) = (selected, found)
    }

    private func total(_ books: [Book]) -> CartTotal {
        let all = Set(books.map(\.id))
        return CartTotal(title: "Select All", books: all) {
            pointed = nil
            model.selectedBookIDs.formUnion(all)
        }
    }

    private var add: CartAction {
        CartAction(symbol: "plus", help: "Add to the Selection", isMain: true) { book in
            pointed = nil
            model.selectedBookIDs.insert(book.id)
        }
    }
}
