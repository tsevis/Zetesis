import SwiftUI

/// A book leafed through beside its place: its pages turn with the pointer dragged across the book or the card.
struct LeafCard: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let desk: LeafDesk
    let book: Book
    let size: CGSize

    static let size = CGSize(width: 372, height: 576)
    private static let margin = 14.0
    /// Under the paper: the track, the buttons and the space between them.
    private static let foot = 50.0

    private var leaf: Leaf? { desk.leaves.indices.contains(desk.shown) ? desk.leaves[desk.shown] : nil }
    private var paper: CGSize {
        CGSize(width: size.width - 2 * Self.margin, height: max(size.height - 2 * Self.margin - Self.foot, 0))
    }

    var body: some View {
        VStack(spacing: 0) {
            pages
            Spacer(minLength: 0)
            track
            Spacer(minLength: 0)
            footer
        }
        .padding(Self.margin)
        .frame(width: size.width, height: size.height)
        // The shadow is the card's alone: on the whole view every page under the first would cast one too.
        .background {
            RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .windowBackgroundColor))
                .shadow(color: .black.opacity(0.28), radius: 20, y: 8)
        }
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .gesture(DragGesture(minimumDistance: LeafDesk.slack)
            .onChanged { desk.drag(from: $0.startLocation, by: $0.translation.width, over: book, model: model) }
            .onEnded { _ in desk.letGo() })
    }

    /// The pages lie on top of each other, and those already seen are turned over at the spine.
    private var pages: some View {
        ZStack {
            if desk.leaves.isEmpty {
                if desk.isCollecting { ProgressView() } else { Image(systemName: "book.closed").foregroundStyle(.tertiary) }
            }
            ForEach(desk.leaves) { leaf in
                LeafPage(leaf: leaf, size: paper)
                    .modifier(PageTurn(lift: LeafPlan.lift(of: leaf.id, turned: reducesMotion ? Double(desk.shown) : desk.turned),
                                       isFlat: reducesMotion))
                    .zIndex(-Double(leaf.id))
            }
        }
        .frame(width: paper.width, height: paper.height)
        .animation(reducesMotion ? nil : .smooth(duration: 0.22), value: desk.turned)
        .contentShape(Rectangle())
        .onTapGesture { read() }
        .help("Read")
    }

    /// How far into the pages shown.
    private var track: some View {
        HStack(spacing: 3) {
            ForEach(desk.leaves) { leaf in
                Capsule().fill(leaf.id == desk.shown ? Color.accentColor : Color.secondary.opacity(0.3)).frame(height: 3)
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Close", systemImage: "xmark") { desk.close() }
                .labelStyle(.iconOnly)
                .keyboardShortcut(.cancelAction)
                .help("Close")
            if let leaf { Text("p. \(leaf.page)").font(.callout.monospacedDigit()).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
            if let pdf = Acrobat.pdf(of: book, in: model.library) {
                Button { open { Acrobat.open(pdf) } } label: { Text(verbatim: "Acrobat") }.help("Open in Acrobat")
            }
            Button("Read") { read() }.buttonStyle(.borderedProminent)
        }
        .lineLimit(1)
    }

    private func read() {
        guard let leaf else { return }
        open {
            openWindow(id: ReaderTarget.windowID,
                       value: model.readerTarget(for: book, page: leaf.page, rowid: leaf.rowid))
        }
    }

    private func open(_ action: () -> Void) {
        action()
        desk.close()
    }
}

/// A page going over at the spine. Drawn at every step of the way, so it stays solid until it is on edge.
private struct PageTurn: ViewModifier, Animatable {
    var lift: Double
    let isFlat: Bool

    nonisolated var animatableData: Double {
        get { lift }
        set { lift = newValue }
    }

    func body(content: Content) -> some View {
        content
            .overlay(Color.black.opacity(isFlat ? 0 : lift * 0.3))
            .rotation3DEffect(.degrees(isFlat ? 0 : -90 * lift), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.35)
            .opacity(lift > 0.99 ? 0 : 1)
    }
}

private struct LeafPage: View {
    let leaf: Leaf
    let size: CGSize

    var body: some View {
        content
            .overlay(alignment: .leading) {
                // The fold at the spine.
                LinearGradient(colors: [.black.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 18)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.black.opacity(0.12)))
            .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private var content: some View {
        switch leaf.content {
        case .picture(let image):
            Image(decorative: image, scale: 1).resizable().scaledToFit()
        case .text(let text):
            Text(text)
                .font(.system(size: 12, design: .serif))
                .foregroundStyle(.black)
                .padding(22)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .background(.white)
        }
    }
}

extension View {
    /// Shows the card of the book leafed through over these shelves or this list.
    func leafsThrough(_ desk: LeafDesk) -> some View {
        coordinateSpace(.named(LeafDesk.space))
            .environment(desk)
            .onScrollPhaseChange { _, phase in if phase != .idle { desk.close() } }
            .onModifierKeysChanged(mask: .option) { _, keys in desk.isFiling = keys.contains(.option) }
            .overlay {
                GeometryReader { area in
                    if let book = desk.book {
                        let size = LeafPlan.card(LeafCard.size, in: area.size)
                        let at = LeafPlan.origin(of: size, beside: desk.place, in: area.size)
                        LeafCard(desk: desk, book: book, size: size)
                            .id(book.id)
                            .offset(x: at.x, y: at.y)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.12), value: desk.book?.id)
            }
            .onDisappear { desk.close() }
    }

    /// A row of a list whose book is leafed through by dragging across it.
    func leafed(_ book: Book) -> some View { modifier(LeafedRow(book: book)) }
}

/// Where a row is, kept without drawing anything again while it scrolls.
@MainActor
final class LeafPlace {
    var frame = CGRect.zero
}

private struct LeafedRow: ViewModifier {
    @Environment(LibraryModel.self) private var model
    @Environment(LeafDesk.self) private var desk
    let book: Book
    @State private var place = LeafPlace()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(LeafDesk.space)) } action: { place.frame = $0 }
            .overlay {
                RowDrag { start, width in
                    desk.drag(from: start, by: width, over: book, at: place.frame, model: model)
                } onEnded: { desk.letGo() }
            }
            .overlay { if desk.isFiling { BookHandle(ids: dragged) } }
    }

    /// The selection when this row is in it, otherwise this book.
    private var dragged: [Int64] {
        model.selectedBookIDs.contains(book.id) ? Array(model.selectedBookIDs) : [book.id]
    }
}

/// Laid over books while ⌥ is held: dragged from here they go to a topic in the sidebar.
struct BookHandle: View {
    @Environment(LibraryModel.self) private var model
    let ids: [Int64]

    var body: some View {
        Color.clear.contentShape(Rectangle())
            .onDrag { NSItemProvider(object: BookDrag.payload(ids) as NSString) } preview: {
                Label(ids.count == 1 ? model.booksByID[ids[0]]?.title ?? "" : "\(ids.count)", systemImage: "book.closed.fill")
                    .lineLimit(1)
                    .padding(8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
    }
}
