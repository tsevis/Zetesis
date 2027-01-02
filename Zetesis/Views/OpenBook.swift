import SwiftUI

/// A book taken in hand where it stands on the shelf: it shows its cover, and its sheets turn with the pointer.
struct StandingBook: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let desk: LeafDesk
    let book: Book
    let area: CGSize
    @State private var cover: CGImage?
    /// Turned from its spine to its cover.
    @State private var isOut = false
    /// How far the arrows hang under the book.
    private static let under = 16.0

    private var turned: Double { reducesMotion ? desk.turned.rounded() : desk.turned }

    var body: some View {
        let traits = model.covers.traits(for: book)
        let stand = LeafPlan.stand(desk.place.frame, aspect: traits.aspect, isOnLedge: desk.place.isOnLedge, in: area)
        let page = stand.page, fold = stand.closedFold + (stand.openFold - stand.closedFold) * min(turned, 1)
        OpenBook(turned: turned, leaves: desk.leaves, art: BookArt(book: book, traits: traits, picture: cover), page: page)
            .rotation3DEffect(.degrees(isOut || !desk.place.isSpine ? 0 : 70), axis: (x: 0, y: 1, z: 0), perspective: 0.3)
            .scaleEffect(isOut ? 1 : desk.place.frame.height / page.height, anchor: .bottom)
            .contentShape(Path(CGRect(x: turned > 0 ? 0 : page.width, y: 0,
                                      width: turned > 0 ? 2 * page.width : page.width, height: page.height)))
            .gesture(DragGesture(minimumDistance: LeafDesk.slack, coordinateSpace: .named(LeafDesk.space))
                .onChanged { desk.drag(from: $0.startLocation, by: $0.translation.width, over: book, model: model) }
                .onEnded { _ in desk.letGo() })
            .onTapGesture { read(isLeft: $0.x < page.width) }
            // Over the whole book, or over its cover while it is closed.
            .overlay(alignment: .bottomTrailing) {
                LeafArrows(desk: desk, hasKeys: true) { desk.close() }.fixedSize()
                    .frame(width: turned > 0 ? 2 * page.width : page.width).offset(y: Self.under)
            }
            .overlay(alignment: .trailing) { LeafWait(desk: desk).frame(width: turned > 0 ? 2 * page.width : page.width) }
            .contextMenu { OpenBookButtons(book: book, read: { read(isLeft: false) }) }
            .offset(x: fold - page.width, y: stand.top)
            .animation(reducesMotion ? nil : desk.pace, value: turned)
            .onAppear { withAnimation(reducesMotion ? nil : .smooth(duration: 0.2)) { isOut = true } }
            .task { cover = await model.covers.picture(book.key, .full) }
    }

    private func read(isLeft: Bool) {
        let leaf = desk.shown(isLeft: isLeft)
        openWindow(id: ReaderTarget.windowID,
                   value: model.readerTarget(for: book, page: leaf?.page ?? desk.page ?? 1, rowid: leaf?.rowid))
        desk.close()
    }
}

/// Two pages wide, with the fold in the middle; closed, it is its cover on the right half. Drawn anew at every
/// step of an animation, so a sheet changes sides when it is on edge.
struct OpenBook: View, Animatable {
    var turned: Double
    let leaves: [Leaf]
    let art: BookArt
    let page: CGSize

    /// How far the boards reach past the pages.
    private static let board = 2.5
    /// Room for the shadow of the closed book.
    private static let margin = 12.0

    nonisolated var animatableData: Double {
        get { turned }
        set { turned = newValue }
    }

    var body: some View {
        let sheet = Int(turned.rounded(.down)), over = turned - Double(sheet)
        ZStack(alignment: .topLeading) {
            if turned > 0 { boards(isWhole: turned >= 0.5) }
            if sheet > 0 { paper(LeafPlan.back(of: sheet - 1), isLeft: true) }
            front(of: over > 0 ? sheet + 1 : sheet).offset(x: page.width)
            if over > 0, over < 0.5 {
                front(of: sheet)
                    .overlay(Color.black.opacity(over * 0.4))
                    .rotation3DEffect(.degrees(-180 * over), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.3)
                    .offset(x: page.width)
            } else if over > 0 {
                paper(LeafPlan.back(of: sheet), isLeft: true)
                    .overlay(Color.black.opacity((1 - over) * 0.4))
                    .rotation3DEffect(.degrees(180 * (1 - over)), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: 0.3)
            }
        }
        .frame(width: 2 * page.width, height: page.height, alignment: .topLeading)
    }

    /// The binding under the pages; its left half is there once the cover has gone over.
    private func boards(isWhole: Bool) -> some View {
        let board = Self.board
        return RoundedRectangle(cornerRadius: 2).fill(art.traits.spine.color)
            .shadow(color: .black.opacity(0.4), radius: 7, y: 3)
            .frame(width: (isWhole ? 2 : 1) * page.width + board * (isWhole ? 2 : 1), height: page.height + board)
            .offset(x: isWhole ? -board : page.width, y: -board)
    }

    @ViewBuilder
    private func front(of sheet: Int) -> some View {
        if sheet == 0 {
            Canvas { context, _ in
                art.drawCover(context, in: CGRect(origin: CGPoint(x: Self.margin, y: Self.margin), size: page))
            }
            .frame(width: page.width + 2 * Self.margin, height: page.height + 2 * Self.margin)
            .padding(-Self.margin)
        } else {
            paper(LeafPlan.front(of: sheet), isLeft: false)
        }
    }

    /// One page; the end paper where the book has no more.
    private func paper(_ index: Int, isLeft: Bool) -> some View {
        ZStack {
            Color(.sRGB, red: 0.975, green: 0.973, blue: 0.965)
            if leaves.indices.contains(index) { LeafPicture(content: leaves[index].content, page: page) }
        }
        .frame(width: page.width, height: page.height)
        .clipped()
        .overlay {
            // The paper goes down into the fold.
            LinearGradient(stops: [.init(color: .black.opacity(0.32), location: 0), .init(color: .black.opacity(0.08), location: 0.08),
                                   .init(color: .clear, location: 0.22)],
                           startPoint: isLeft ? .trailing : .leading, endPoint: isLeft ? .leading : .trailing)
        }
    }
}

private struct LeafPicture: View {
    let content: Leaf.Content
    let page: CGSize
    /// A page this much wider or narrower than the book is shown whole, with paper round it.
    private static let tolerance = 0.18

    var body: some View {
        switch content {
        case .picture(let image):
            let ratio = Double(image.width) / Double(max(image.height, 1)) / (page.width / page.height)
            Image(decorative: image, scale: 1).resizable()
                .aspectRatio(contentMode: abs(ratio - 1) < Self.tolerance ? .fill : .fit)
        case .text(let text):
            Text(text)
                .font(.system(size: max(page.height / 40, 5), design: .serif))
                .foregroundStyle(.black)
                .padding(page.width * 0.1)
                .frame(width: page.width, height: page.height, alignment: .topLeading)
        }
    }
}

extension View {
    /// Lets the books of these shelves be leafed through where they stand.
    func leafsThrough(_ desk: LeafDesk) -> some View {
        coordinateSpace(.named(LeafDesk.space))
            .environment(desk)
            .onScrollPhaseChange { _, phase in if phase != .idle { desk.close() } }
            // Told to the shelves on screen, and to no shelf that comes later.
            .onChange(of: desk.asked) { if desk.asked != nil { Task { desk.asked = nil } } }
            .onModifierKeysChanged(mask: .option) { _, keys in desk.isFiling = keys.contains(.option) }
            .overlay {
                GeometryReader { area in
                    if let book = desk.book { StandingBook(desk: desk, book: book, area: area.size).id(book.id) }
                }
            }
            .onDisappear { desk.close() }
    }
}

/// Laid over the books of a shelf while ⌥ is held: dragged from here they go to a topic's
/// label, all of which come out as they are lifted.
struct BookHandle: View {
    @Environment(LibraryModel.self) private var model
    let ids: [Int64]

    var body: some View {
        Color.clear.contentShape(Rectangle())
            .onDrag {
                model.showsAllTopics = true
                model.isFiling = true
                let provider = NSItemProvider()
                provider.register(model.held(ids))
                return provider
            } preview: {
                Label(ids.count == 1 ? model.booksByID[ids[0]]?.title ?? "" : "\(ids.count)", systemImage: "book.closed.fill")
                    .lineLimit(1)
                    .padding(8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
    }
}
