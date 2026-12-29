import SwiftUI

/// On the page of a book, in every room: the book opens there and its pages turn, by the arrows or by hand.
struct LeafThrough: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let book: Book
    @State private var desk = LeafDesk()
    @State private var cover: CGImage?
    @State private var width = 0.0

    /// Of the room the open book has, for its shadow.
    private static let edge = 6.0
    private static let shapes = 0.55...1.4

    var body: some View {
        VStack(spacing: 10) {
            if desk.book == nil {
                Button { desk.open(book, model: model) } label: {
                    Label("Leaf Through", systemImage: "book.pages").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .disabled(!model.libraryIsReachable)
                .help("The book opens here, and its pages turn")
            } else {
                open
                LeafArrows(desk: desk) { desk.close() }
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: desk.book == nil)
        .onDisappear { desk.close() }
        .task { cover = await model.covers.picture(book.key, .full) }
    }

    private var open: some View {
        let traits = model.covers.traits(for: book), across = max(width - 2 * Self.edge, 2)
        let page = CGSize(width: across / 2, height: across / 2 / min(max(traits.aspect, Self.shapes.lowerBound), Self.shapes.upperBound))
        let turned = reducesMotion ? desk.turned.rounded() : desk.turned
        return OpenBook(turned: turned, leaves: desk.leaves, art: BookArt(book: book, traits: traits, picture: cover), page: page)
            .overlay { LeafWait(desk: desk) }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: LeafDesk.slack)
                .onChanged { desk.drag(from: $0.startLocation, by: $0.translation.width, over: book, model: model) }
                .onEnded { _ in desk.letGo() })
            .onTapGesture { read(isLeft: $0.x < page.width) }
            .animation(reducesMotion ? nil : desk.pace, value: turned)
            .padding(.vertical, Self.edge)
            .help("Click a page to read from there")
    }

    private func read(isLeft: Bool) {
        let leaf = desk.shown(isLeft: isLeft)
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: leaf?.page ?? desk.page ?? 1, rowid: leaf?.rowid))
    }
}

/// Turns the pages of an open book, says where it is open, and puts it back.
struct LeafArrows: View {
    let desk: LeafDesk
    /// The arrow keys turn its pages and Esc closes it, for a book in hand. Beside a room those keys are the room's.
    var hasKeys = false
    let close: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            arrow("Previous Page", "chevron.left", by: -1, key: .leftArrow, isOff: desk.turned == 0)
            Text(verbatim: desk.page.map { String(localized: "p. \($0)") } ?? "–").monospacedDigit().font(.callout.weight(.medium)).frame(minWidth: 58)
            arrow("Next Page", "chevron.right", by: 1, key: .rightArrow, isOff: desk.isAtEnd)
            Button(action: close) { Image(systemName: "xmark").frame(width: 28, height: 24).contentShape(Rectangle()) }
                .keyboardShortcut(hasKeys ? .cancelAction : nil)
                .help("Close the Book").accessibilityLabel("Close the Book")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6).padding(.vertical, 3)
        .floating()
    }

    private func arrow(_ name: LocalizedStringKey, _ icon: String, by sheets: Int, key: KeyEquivalent, isOff: Bool) -> some View {
        Button { desk.turn(by: sheets) } label: {
            Image(systemName: icon).fontWeight(.semibold).frame(width: 34, height: 24).contentShape(Rectangle())
        }
        .keyboardShortcut(hasKeys ? KeyboardShortcut(key, modifiers: []) : nil)
        .disabled(isOff)
        .help(name).accessibilityLabel(name)
    }
}

/// Over a book whose pages are still being drawn: a file on another disk takes a moment.
struct LeafWait: View {
    let desk: LeafDesk

    var body: some View {
        if desk.isWaiting {
            ProgressView().controlSize(.small).padding(9).background(.regularMaterial, in: Circle())
                .accessibilityLabel("Opening the book…")
        }
    }
}
