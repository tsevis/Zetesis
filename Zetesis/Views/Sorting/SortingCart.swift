import SwiftUI

/// One topic's cart in the sorting room, as it stands under the topic's shelf.
struct SortingCart: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    let books: [Book]
    /// Which of the carts this is, for asking for its covers.
    let number: Int
    @State private var pointed: Book?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button { model.go(to: .topic(topic)) } label: {
                    HStack(spacing: 5) {
                        Text(Topic.displayName(topic)).font(.headline).lineLimit(1)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .help("Show the Shelf")
                Text(books.count, format: .number).foregroundStyle(Paper.thread).fontWeight(.semibold).monospacedDigit()
                Spacer(minLength: 8)
                if let pointed { Text(verbatim: pointed.title).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(.horizontal, 14)
            TopicTray(topic: topic, books: books) { pointed = $0 }
        }
        .task(id: books.map(\.key)) {
            model.covers.want(books.map(\.key), shelf: CoverDesk.cartShelf(number))
            if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        }
        .onDisappear { model.covers.want([], shelf: CoverDesk.cartShelf(number)) }
    }
}
