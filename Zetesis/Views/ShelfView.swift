import SwiftUI

/// The library as shelves: far away a wall of covers, nearer spines, nearest covers facing out.
struct ShelfView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("shelfZoom") private var zoomValue = ShelfZoom.standard
    @State private var pointer = ShelfPointer()
    @State private var leaves = LeafDesk()
    @State private var pinchStart: Double?
    /// Measured inside the scroll view: where the scroll bar is always shown, the shelves are narrower than the view.
    @State private var width = 0.0
    @FocusState private var isFocused: Bool
    /// The books a cart sends to their places here, and where the shelves are in the window for them.
    @State private var flights = BookFlights()
    @State private var balloon = CopyBalloonDesk()
    @State private var wall = ShelfPlace()
    static let margin = 28.0
    /// Above the first shelf and under the last.
    static let padding = 12.0

    var body: some View {
        let zoom = ShelfZoom(value: zoomValue)
        let rows = width > 2 * Self.margin ? model.shelfRows(zoom, width: width - 2 * Self.margin) : []
        ScrollViewReader { scroller in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        ShelfRowView(row: row, level: zoom.level, rowHeight: zoom.rowHeight, pointer: pointer, open: open)
                            .onAppear { model.covers.want(keys(row), shelf: row.id) }
                            .onDisappear { model.covers.want([], shelf: row.id) }
                    }
                }
                .padding(.vertical, Self.padding)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { wall.frame = $0 }
            }
            // The arrow keys go to the shelves once a book is clicked, rather than staying with the search field.
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            // The empty wall under the last shelf counts as well: a click there puts back the book in hand.
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded {
                isFocused = true
                leaves.close()
            })
            .onChange(of: model.searchGeneration) { scroll(scroller, rows, to: bestMatch(in: rows)) }
            // A book that opens beside the shelves makes them narrower and moves every book, itself too.
            .onChange(of: width) { scroll(scroller, rows, to: model.selectedBook?.id, isAnimated: false) }
            .onChange(of: zoom.level) { scroll(scroller, rows, to: model.selectedBookIDs.first) }
            .onMoveCommand { direction in
                if let id = neighbour(direction, in: rows) {
                    model.selectedBookIDs = [id]
                    scroll(scroller, rows, to: id)
                }
            }
        }
        .overlay { emptyMessage(isEmpty: width > 0 && rows.isEmpty) }
        .leafsThrough(leaves)
        .background(LinearGradient(colors: ShelfLook(colorScheme).wall, startPoint: .top, endPoint: .bottom))
        .gesture(pinch)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                // Each topic has a cart of its own: one topic's cart does not roll away for another's.
                if let topic = model.cartTopic { TopicCart(topic: topic).id(topic) }
                ShelfBar(pointer: pointer, leaves: leaves, zoom: $zoomValue)
            }
        }
        .overlay { BookFlightsView(flights: flights, rows: rows, zoom: zoom, wall: wall) }
        .environment(flights)
        .overlay { CopyBalloonLayer(desk: balloon) }
        .environment(balloon)
        .onScrollPhaseChange { _, phase in if phase != .idle { balloon.close() } }
        .task(id: model.booksRevision) {
            if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        }
    }

    @ViewBuilder
    private func emptyMessage(isEmpty: Bool) -> some View {
        if isEmpty { ContentUnavailableView("No Books Here", systemImage: "books.vertical") }
    }

    // MARK: - Moving about

    private func keys(_ row: ShelfRow) -> [String] { row.slots.compactMap { model.booksByID[$0.item.id]?.key } }

    private func bestMatch(in rows: [ShelfRow]) -> Int64? {
        guard model.isQuerying else { return nil }
        let pages = rows.lazy.flatMap(\.slots).compactMap { slot -> (id: Int64, pages: Int)? in
            if case .match(let pages) = slot.item.standing { (slot.item.id, pages) } else { nil }
        }
        return pages.max { $0.pages < $1.pages }?.id
    }

    private func scroll(_ scroller: ScrollViewProxy, _ rows: [ShelfRow], to id: Int64?, isAnimated: Bool = true) {
        guard let id, let row = rows.first(where: { $0.slots.contains { $0.item.id == id } }) else { return }
        withAnimation(isAnimated ? .default : nil) { scroller.scrollTo(row.id, anchor: .center) }
    }

    private func neighbour(_ direction: MoveCommandDirection, in rows: [ShelfRow]) -> Int64? {
        guard let first = rows.first?.slots.first else { return nil }
        guard let selected = model.selectedBookIDs.first,
              let index = rows.firstIndex(where: { $0.slots.contains { $0.item.id == selected } }),
              let place = rows[index].slots.firstIndex(where: { $0.item.id == selected }) else { return first.item.id }
        let books = rows.flatMap(\.slots), at = rows[..<index].reduce(place) { $0 + $1.slots.count }
        func nearest(in row: ShelfRow) -> Int64? {
            let x = rows[index].slots[place].x
            return row.slots.min { abs($0.x - x) < abs($1.x - x) }?.item.id
        }
        switch direction {
        case .left: return at > 0 ? books[at - 1].item.id : nil
        case .right: return at + 1 < books.count ? books[at + 1].item.id : nil
        case .up: return index > 0 ? nearest(in: rows[index - 1]) : nil
        case .down: return index + 1 < rows.count ? nearest(in: rows[index + 1]) : nil
        @unknown default: return nil
        }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? zoomValue
                pinchStart = start
                let doublings: Double = log2(Double(value.magnification))
                zoomValue = min(max(start + doublings / 3, 0), 1)
            }
            .onEnded { _ in pinchStart = nil }
    }

    private func open(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}

/// Under the shelves: the book at the pointer, how many covers are still to come, and the distance.
struct ShelfBar: View {
    @Environment(LibraryModel.self) private var model
    let pointer: ShelfPointer
    let leaves: LeafDesk
    @Binding var zoom: Double

    var body: some View {
        HStack(spacing: 12) {
            if let book = leaves.book ?? pointer.book.flatMap({ model.booksByID[$0] }) {
                Text(book.title).fontWeight(.semibold).lineLimit(1)
                if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary).lineLimit(1) }
                TopicChip(book: book).fixedSize()
                Text("\(book.pages) pages").foregroundStyle(.secondary).fixedSize()
                if let page = leaves.page {
                    Text("p. \(page)").monospacedDigit().fontWeight(.semibold).fixedSize()
                } else {
                    Text("Drag to leaf through").foregroundStyle(.tertiary).lineLimit(1).layoutPriority(-1)
                }
            } else if let progress = model.covers.progress {
                ProgressView().controlSize(.small)
                Text("Preparing covers: \(progress.done) of \(progress.total)").foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            distance
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var distance: some View {
        HStack(spacing: 6) {
            Button("Farther", systemImage: "square.grid.4x3.fill") { step(-1) }
                .keyboardShortcut("-")
                .help("The whole library on one wall")
            Slider(value: $zoom, in: 0...1).frame(width: 130).labelsHidden()
                .accessibilityLabel("Distance from the shelves")
            Button("Nearer", systemImage: "book.closed.fill") { step(1) }
                .keyboardShortcut("+")
                .help("Covers facing out")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private func step(_ direction: Double) {
        zoom = min(max(zoom + direction * ShelfZoom.step, 0), 1)
    }
}
