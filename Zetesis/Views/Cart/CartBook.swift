import SwiftUI

/// What a button over a book on a cart does.
struct CartAction {
    let symbol: String
    let help: LocalizedStringKey
    /// The one thing the cart is for, drawn in the accent colour.
    var isMain = false
    let run: (Book) -> Void
}

/// A book's cover with its picture, which is loaded when the cover is made.
struct CartCover: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let height: Double
    var isSelected = false
    @State private var picture: CGImage?

    var body: some View {
        CartBookFace(book: book, traits: model.covers.traits(for: book), picture: picture, height: height, isSelected: isSelected)
            // Asked again when the cover is made, which is when its traits arrive.
            .task(id: "\(book.key)#\(model.covers.traits[book.key] != nil)") {
                let found = await model.covers.picture(book.key, .full)
                if !Task.isCancelled { picture = found }
            }
    }
}

/// A book standing on a cart: under the pointer it rises and shows what can be done with it.
struct CartBookView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(BookFlights.self) private var flights: BookFlights?
    let book: Book
    let height: Double
    let actions: [CartAction]
    /// Filed by a person under another topic: marked, so moving it is a second thought.
    var isFiledByHand = false
    /// A click on the book.
    let picked: (Book) -> Void
    let pointed: (Book?) -> Void
    @State private var isHovered = false

    private static let buttonSide = 22.0

    var body: some View {
        let isSelected = model.selectedBookIDs.contains(book.id)
        VStack(spacing: 2) {
            // Made for the one book under the pointer, and not for all that wait.
            ZStack { if isHovered { HStack(spacing: 5) { ForEach(actions, id: \.symbol) { button($0) } }.transition(.opacity) } }
                .frame(height: Self.buttonSide)
            CartCover(book: book, height: height, isSelected: isSelected)
                .overlay(alignment: .topLeading) { if isFiledByHand { pin } }
                // Where the cover is in the window, for the way from here to the shelf.
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    let margin = CartBookFace.margin
                    flights?.standing[book.id] = CGRect(x: frame.minX + margin, y: frame.minY + margin,
                                                        width: frame.width - 2 * margin, height: frame.height - margin)
                }
                .offset(y: isHovered || isSelected ? -4 : 0)
                .contentShape(Rectangle())
                // On the cover alone: over the buttons, a hand that moved a little began to drag the book, a quick second
                // click opened it, and every click also chose it and moved the cart from under the pointer.
                .gesture(TapGesture(count: 2).onEnded { read() })
                .simultaneousGesture(TapGesture().onEnded { picked(book) })
                .draggable(BookDrag.payload(book.id))
        }
        .frame(minWidth: CGFloat(actions.count) * (Self.buttonSide + 5))
        .contentShape(Rectangle())
        .onHover { isOver in
            isHovered = isOver
            pointed(isOver ? book : nil)
        }
        .animation(.snappy(duration: 0.18), value: isHovered)
        .contextMenu {
            ForEach(actions, id: \.symbol) { action in
                Button { action.run(book) } label: { Label(action.help, systemImage: action.symbol) }
            }
            Divider()
            OpenBookButtons(book: book, read: read)
            MoveToTopicMenu(books: [book])
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(book.title)
        .onDisappear { flights?.standing[book.id] = nil }
    }

    private func button(_ action: CartAction) -> some View {
        Button { action.run(book) } label: {
            Image(systemName: action.symbol).font(.system(size: 11, weight: .bold))
                .foregroundStyle(action.isMain ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(width: Self.buttonSide, height: Self.buttonSide)
                .background(action.isMain ? AnyShapeStyle(House.accent) : AnyShapeStyle(.regularMaterial), in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(action.help)
        .accessibilityLabel(action.help)
    }

    private var pin: some View {
        Image(systemName: "pin.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
            .frame(width: 17, height: 17)
            .background(.black.opacity(0.55), in: Circle())
            .padding(CartBookFace.margin + 3)
            .help("You filed this book under \(Topic.displayName(book.topic))")
    }

    private func read() {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}
