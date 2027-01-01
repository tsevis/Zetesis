import SwiftUI

/// The cart of a new shelf: books that may belong on it, by its name at first and then by the books put there.
/// A click sends a book up; others come when asked, or when the person says in other words what they look for.
struct StartCart: View {
    @Environment(LibraryModel.self) private var model
    @Environment(BookFlights.self) private var flights: BookFlights?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let topic: String
    @State private var pointed: Book?
    @State private var words = ""

    @State private var isFinding = false
    /// Where the button for finding books is, in the window.
    @State private var finder = CGRect.zero

    private static let fieldWidth = 180.0

    var body: some View {
        let books = model.firstBooks(for: topic)
        VStack(spacing: 0) {
            header(books)
            if !books.isEmpty {
                CartTray(books: books, bookHeight: TopicCart.bookHeight) { book in
                    CartBookView(book: book, height: TopicCart.bookHeight, actions: actions,
                                 isFiledByHand: !book.autoTopic && !Topic.isUnsorted(book.topic),
                                 picked: putUp, pointed: { pointed = $0 })
                        .opacity(flights?.inAir.contains(book.id) == true ? 0 : 1)
                }
            }
        }
        .background(LinearGradient(colors: ShelfLook(colorScheme).wall, startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .top) { Divider() }
        .animation(reducesMotion ? nil : .snappy(duration: 0.3), value: books.map(\.id))
        .onAppear { words = model.starts.words[topic] ?? "" }
        .task(id: model.startCause(of: topic)) { await model.gatherFirstBooks(for: topic) }
        .task(id: books.map(\.key)) { wantCovers(of: books) }
        .onDisappear { model.covers.want([], shelf: CoverDesk.cartShelf()) }
    }

    private func header(_ books: [Book]) -> some View {
        HStack(spacing: 8) {
            CartGlyph().fill(House.accent).frame(width: 19, height: 17)
            Text("On the Cart").fontWeight(.semibold).fixedSize()
            caption(isEmpty: books.isEmpty).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 8)
            TextField("In other words…", text: $words)
                .textFieldStyle(.roundedBorder)
                .frame(width: Self.fieldWidth)
                .onSubmit { model.starts.ask(words, for: topic) }
                .help("Write what the shelf is about in other words, in any language, and press Return")
            Button("Find Books", systemImage: "magnifyingglass") { isFinding = true }
                .fixedSize()
                .help("Choose books from your library")
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { finder = $0 }
                .finder(isOpen: $isFinding, topic: topic, edge: .top) { model.putUp($0, on: topic, by: reducesMotion ? nil : flights, from: finder) }
            if model.hasMoreFirstBooks(for: topic) {
                Button("Bring Others", systemImage: "arrow.trianglehead.2.clockwise") { model.bringOthers(for: topic) }
                    .fixedSize()
                    .help("Other books come in place of these")
            }
            // With few books near the name it says what it is; otherwise it is there and keeps quiet.
            let shop = Button("Books You Do Not Have", systemImage: "storefront") { model.enter(.window) }
                .help("The shop window of this topic: books your library lacks, and free ones")
            if model.lacksFirstBooks(for: topic) { shop.fixedSize() } else { shop.labelStyle(.iconOnly) }
            if model.hasSentBack(from: topic) {
                Button("Bring Back the Books I Sent Away", systemImage: "arrow.uturn.backward") { model.bringBack(to: topic) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Bring Back the Books I Sent Away")
            }
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 14)
        .frame(height: 38)
    }

    /// The book under the pointer and where it stands now, or what the cart is.
    @ViewBuilder
    private func caption(isEmpty: Bool) -> some View {
        if let pointed, !isEmpty {
            Text(verbatim: pointed.title).foregroundStyle(.primary)
            Text("From \(Topic.displayName(pointed.topic))")
        } else if let coming = model.starts.coming[topic]?.count, coming > 0 {
            ProgressView().controlSize(.small)
            Text("New books being read for this shelf: \(coming)")
        } else if model.starts.looking == topic, isEmpty {
            ProgressView().controlSize(.small)
            Text("Looking through your books…")
        } else if isEmpty {
            Text("No book of yours is near this name. Say it in other words.")
        } else if model.count(inTopic: topic) < TopicStart.enough {
            Text("Near the name of this shelf. Click a book to put it up.")
        } else {
            Text("Books like the ones on this shelf")
        }
    }

    private var actions: [CartAction] {
        [CartAction(symbol: "arrow.uturn.backward", help: "Not for This Shelf") { book in
            pointed = nil
            model.sendBack(book, from: topic)
        }, CartAction(symbol: "plus", help: "Put on the Shelf", isMain: true, run: putUp)]
    }

    /// The book flies to its place, where there are shelves over the cart.
    private func putUp(_ book: Book) {
        guard flights?.inAir.contains(book.id) != true else { return }
        pointed = nil
        model.putUp([book], on: topic, by: reducesMotion ? nil : flights)
    }

    private func wantCovers(of books: [Book]) {
        model.covers.want(books.map(\.key), shelf: CoverDesk.cartShelf())
        if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
    }
}

extension LibraryModel {
    /// How long the cart has to stop drawing a book before it is moved, as CartTray has.
    private static let handover: Duration = .milliseconds(40)

    /// Puts books on a new shelf, to be undone together. Where there are shelves in view they fly there: from the cart, or
    /// from `place`. Papers among them stand there too: the person chose them for this shelf.
    func putUp(_ books: [Book], on topic: String, by flights: BookFlights?, from place: CGRect? = nil) {
        guard let flights else { return file(books, on: topic) }
        if let place {
            flights.launch(books, from: place, covers: covers)
        } else {
            flights.launch(books, within: .infinite, covers: covers)
        }
        Task {
            try? await Task.sleep(for: Self.handover)
            file(books, on: topic)
        }
    }
}
