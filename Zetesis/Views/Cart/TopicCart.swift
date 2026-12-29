import SwiftUI

/// The cart beside a topic's shelf: books of other topics that are like this one's, waiting to be put
/// on the shelf or sent back. It comes from below once the shelf is on show, and stands under the topic's books,
/// in the list and on the shelves alike.
/// A cart left empty rolls away to the left, and then the room it stood in closes.
struct TopicCart: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let topic: String
    @AppStorage("cartIsOpen") private var isOpen = true
    @AppStorage("cartShowsFiledByHand") private var showsFiledByHand = false
    @State private var pointed: Book?
    /// The cart has been out with books on it, and has not rolled away since.
    @State private var isOut = false
    @State private var hasCome = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// The shelf is seen first, and then the cart coming.
    private static let wait: Duration = .milliseconds(90)

    static let bookHeight = 96.0

    var body: some View {
        let books = model.cart(for: topic, withFiledByHand: showsFiledByHand)
        VStack(spacing: 0) {
            // An empty cart is here only for as long as it takes to roll away.
            if hasCome, !books.isEmpty || isOut {
                VStack(spacing: 0) {
                    header(books.count)
                    if isOpen {
                        TopicTray(topic: topic, books: books) { pointed = $0 }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .background(LinearGradient(colors: ShelfLook(colorScheme).wall, startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) { Divider() }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.3), value: books.map(\.id))
        .animation(.snappy(duration: 0.3), value: isOpen)
        .onChange(of: books.isEmpty, initial: true) { _, isEmpty in isOut = isOut || !isEmpty }
        .task {
            try? await Task.sleep(for: Self.wait)
            withAnimation(reducesMotion ? nil : .spring(duration: 0.45, bounce: 0.12)) { hasCome = true }
        }
        .task(id: books.isEmpty) { await close(if: books.isEmpty) }
        .task(id: books.map(\.key)) { wantCovers(of: books) }
        .onDisappear { model.covers.want([], shelf: CoverDesk.cartShelf()) }
    }

    /// Waits for the empty cart to roll away, then closes the room it stood in. Books that come back
    /// meanwhile, as when a move is undone, keep it open.
    private func close(if isEmpty: Bool) async {
        guard isEmpty, isOut else { return }
        if isOpen { try? await Task.sleep(for: .seconds(CartRoll.time)) }
        guard !Task.isCancelled else { return }
        withAnimation(.snappy(duration: 0.3)) { isOut = false }
    }

    private func header(_ count: Int) -> some View {
        HStack(spacing: 8) {
            CartGlyph().fill(House.accent).frame(width: 19, height: 17)
            Text("On the Cart · \(count)").fontWeight(.semibold).fixedSize()
            caption.foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 8)
            menu
            Button(fold, systemImage: isOpen ? "chevron.down" : "chevron.up") { isOpen.toggle() }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help(fold)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .frame(height: 34)
    }

    private var fold: LocalizedStringKey { isOpen ? "Hide the Cart" : "Show the Cart" }

    /// The book under the pointer and where it stands now, or what the cart is.
    @ViewBuilder
    private var caption: some View {
        if let pointed {
            Text(verbatim: pointed.title).foregroundStyle(.primary)
            Text("From \(Topic.displayName(pointed.topic))")
        } else {
            Text("Books like the ones on this shelf")
        }
    }

    private var menu: some View {
        Menu {
            // Also on the cart's handle, which the keyboard does not reach.
            if !model.cart(for: topic).isEmpty {
                Button("Put All on the Shelf") { model.shelveCart(of: topic) }
                Divider()
            }
            Toggle("Also Books I Filed Myself", isOn: $showsFiledByHand)
            if model.hasSentBack(from: topic) {
                Button("Bring Back the Books I Sent Away") { model.bringBack(to: topic) }
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    /// The covers of the books on the cart are made before those of the rest of the library.
    private func wantCovers(of books: [Book]) {
        model.covers.want(books.map(\.key), shelf: CoverDesk.cartShelf())
        if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
    }
}

/// A topic's cart with its books, and what can be done with each and with all of them.
struct TopicTray: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    let books: [Book]
    let pointed: (Book?) -> Void

    var body: some View {
        CartTray(books: books, bookHeight: TopicCart.bookHeight, total: total) { book in
            CartBookView(book: book, height: TopicCart.bookHeight, actions: actions,
                         isFiledByHand: !book.autoTopic && !Topic.isUnsorted(book.topic),
                         picked: { model.selectedBookIDs = [$0.id] }, pointed: pointed)
        }
    }

    /// The handle puts on the shelf what waits for it; books a person filed elsewhere stay on the cart.
    private var total: CartTotal? {
        let waiting = model.cart(for: topic)
        guard !waiting.isEmpty else { return nil }
        return CartTotal(title: "Put All on the Shelf", help: "They stay marked as sorted automatically",
                         books: Set(waiting.map(\.id)), isShelved: true) {
            pointed(nil)
            model.shelveCart(of: topic)
        }
    }

    private var actions: [CartAction] {
        [CartAction(symbol: "arrow.uturn.backward", help: "Not for This Shelf") { book in
            pointed(nil)
            model.sendBack(book, from: topic)
        }, CartAction(symbol: "plus", help: "Put on the Shelf", isMain: true) { book in
            pointed(nil)
            model.shelve(book, on: topic)
        }]
    }
}
