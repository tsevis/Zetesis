import SwiftUI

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
        .animation(.snappy(duration: 0.3), value: books.map(\.id))
        .task(id: "\(model.selectedBookIDs.sorted())|\(model.desk.hasVectors)") { await fill() }
    }

    private func header(_ books: [Book]) -> some View {
        HStack(spacing: 8) {
            CartGlyph().fill(House.accent).frame(width: 19, height: 17)
            Text("Books Like These · \(books.count)").fontWeight(.semibold).fixedSize()
            if let pointed { Text(verbatim: pointed.title).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 8)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .frame(height: 34)
        .background(RoomTrim())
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
