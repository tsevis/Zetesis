import SwiftUI

/// A shelf before the globe with all the books of a country, of a language or of an author, so that each can be taken,
/// also those that lie deep in a pile.
struct GlobeShelf: View {
    @Environment(LibraryModel.self) private var model
    let books: [Book]
    /// A click on a book.
    let choose: (Book) -> Void
    let read: (Book) -> Void

    private static let bookHeight = 92.0, margin = 16.0
    /// With the button over a book, and the board under it.
    private static let height = bookHeight + 48

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .bottom, spacing: 3) {
                    ForEach(books) { book in
                        CartBookView(book: book, height: Self.bookHeight, actions: [CartAction(symbol: "book", help: "Read", isMain: true, run: read)],
                                     picked: choose) { _ in }
                            .help(book.title)
                    }
                }
                .padding(.horizontal, Self.margin)
                // They stand on the board, and not behind it.
                .padding(.bottom, CourseLedge.height - CourseLedge.standing)
                .frame(height: Self.height, alignment: .bottom)
            }
            .scrollIndicators(.never)
            .frame(height: Self.height)
            .background(alignment: .bottom) { CourseLedge().frame(height: CourseLedge.height, alignment: .top) }
            .onChange(of: model.selectedBook?.id) { _, id in
                if let id, books.contains(where: { $0.id == id }) { withAnimation(.smooth) { reader.scrollTo(id) } }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Books")
    }
}
