import SwiftUI

/// The library as shelves: far away a wall of covers, nearer spines, nearest covers facing out.
struct ShelfView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme
    /// The distance the books are set out for; the hand may be on its way to another.
    @State private var distance = UserDefaults.standard.object(forKey: ShelfZoom.key) as? Double ?? ShelfZoom.standard
    /// The book to be found again where it was, once they are set out anew.
    @State private var kept: Int64?
    @State private var pointer = ShelfPointer()
    @State private var leaves = LeafDesk()
    /// Measured inside the scroll view: where the scroll bar is always shown, the shelves are narrower than the view.
    @State private var width = 0.0
    /// How tall the window leaves the shelves: under the last with books, empty ones go on to the foot of the room.
    @State private var height = 0.0
    @FocusState private var isFocused: Bool
    /// The books a cart sends to their places here, and where the shelves are in the window for them.
    @State private var flights = BookFlights()
    @State private var balloon = CopyBalloonDesk()
    @State private var wall = ShelfPlace()
    /// The part of the window that shows them.
    @State private var room = ShelfPlace()
    @State private var position = ScrollPosition()
    /// The shelf that was on show when the room was left.
    @State private var left: Shelf?
    @Environment(BookJourney.self) private var journey: BookJourney?
    static let margin = 28.0
    /// Where a scroll bar stands that never goes away: the boards run on under it, to the side of the room.
    static let gutter = 20.0
    /// Above the first shelf and under the last.
    static let padding = 12.0

    var body: some View {
        let zoom = ShelfZoom(value: distance)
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
                // Told, or it is guessed from the shelves seen so far, and there is no going to those further down.
                .frame(height: Double(rows.count) * Self.pitch(zoom), alignment: .top)
                .padding(.top, Self.padding)
                .background(alignment: .top) { if zoom.level != .wall { ShelfTop(height: Self.padding) } }
                .padding(.bottom, foot(rows.count, zoom))
                .background(alignment: .bottom) {
                    if zoom.level != .wall {
                        EmptyShelves(floor: Self.floor(zoom)).frame(height: foot(rows.count, zoom))
                    }
                }
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    if let topic = signedTopic { StartPlaces(topic: topic, zoom: zoom, filled: rows.first, width: width) }
                }
                .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { wall.frame = $0 }
            }
            .scrollClipDisabled()
            .scrollPosition($position)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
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
            .onChange(of: width) {
                scroll(scroller, rows, to: journey?.wanted ?? model.selectedBook?.id, isAnimated: false)
                journey?.wanted = nil
            }
            .onAppear { arrive(scroller, rows) }
            .onDisappear { left = model.place(in: .shelves) }
            // Those who go back to the library take the books in view along, from where they stand now.
            .onChange(of: rows, initial: true) { journey?.places[.shelves] = .init(stands: stands(rows, zoom), corner: wall) }
            .onChange(of: distance) { bringToMiddle(kept, in: rows, zoom) }
            .onKeyPress(.space) {
                guard let id = pointer.book ?? model.selectedBookIDs.first else { return .ignored }
                leaves.asked = id
                return .handled
            }
            .onKeyPress(.return) {
                guard let book = model.selectedBook else { return .ignored }
                openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
                return .handled
            }
            .onMoveCommand { direction in
                // The arrows turn the pages of a book in hand.
                guard leaves.book == nil else {
                    if direction == .left || direction == .right { leaves.turn(by: direction == .right ? 1 : -1) }
                    return
                }
                if let id = neighbour(direction, in: rows) {
                    model.selectedBookIDs = [id]
                    scroll(scroller, rows, to: id)
                }
            }
        }
        .modifier(ShelfNearing(zoom: zoom) { value in
            balloon.close()
            kept = bookToKeep(in: rows, zoom, goingTo: ShelfZoom(value: value))
            distance = value
        })
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { room.frame = $0 }
        .clipped()
        .overlay { emptyMessage(isEmpty: width > 0 && rows.isEmpty && model.startingTopic == nil) }
        .leafsThrough(leaves)
        .background { RoomWall() }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                PapersElsewhere()
                NewcomersNote()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                // Each topic has a cart of its own: one topic's cart does not roll away for another's.
                if let topic = model.startingTopic {
                    StartCart(topic: topic).id(topic)
                } else if let topic = model.cartTopic {
                    TopicCart(topic: topic).id(topic)
                }
                ShelfBar(pointer: pointer, leaves: leaves)
            }
        }
        .overlay { BookFlightsView(flights: flights, rows: rows, zoom: zoom, wall: wall) }
        .environment(flights)
        .overlay { CopyBalloonLayer(desk: balloon) }
        .lightsSign(of: model.cartTopic)
        .takesFiles()
        .environment(balloon)
        .onScrollPhaseChange { _, phase in if phase != .idle { balloon.close() } }
        .task(id: model.booksRevision) {
            if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        }
    }

    private static func floor(_ zoom: ShelfZoom) -> Double { ShelfRowView.headroom(zoom.level) + zoom.rowHeight }

    /// From one shelf to the next.
    private static func pitch(_ zoom: ShelfZoom) -> Double { floor(zoom) + ShelfRowView.footroom(zoom.level) }

    /// The room left under the last shelf.
    private func foot(_ rows: Int, _ zoom: ShelfZoom) -> Double {
        guard zoom.level != .wall else { return Self.padding }
        return max(0, height - Self.padding - Double(rows) * Self.pitch(zoom))
    }

    /// The topic whose shelf waits for its first books, or has just got the last of them.
    private var signedTopic: String? {
        model.startingTopic.flatMap { model.count(inTopic: $0) < TopicStart.enough || model.starts.lit == $0 ? $0 : nil }
    }

    @ViewBuilder
    private func emptyMessage(isEmpty: Bool) -> some View {
        if isEmpty { ContentUnavailableView("No Books Here", systemImage: "books.vertical") }
    }

    // MARK: - Moving about

    /// The room stands as it was left. One comes back to the book that was clicked or is in hand; a shelf that is
    /// another than before is seen from its beginning.
    private func arrive(_ scroller: ScrollViewProxy, _ rows: [ShelfRow]) {
        guard let left else { return }
        if let book = journey?.wanted ?? model.selectedBook?.id {
            scroll(scroller, rows, to: book, isAnimated: false)
        } else if left != model.place(in: .shelves) {
            position.scrollTo(edge: .top)
        }
        journey?.wanted = nil
    }

    /// The book in the middle of the room stays there when the shelves are set out for another distance. Where covers turn
    /// to spines, the book in hand is looked for instead. Nil at the top of the shelves: one stays at the top.
    private func bookToKeep(in rows: [ShelfRow], _ zoom: ShelfZoom, goingTo next: ShelfZoom) -> Int64? {
        if next.level != zoom.level, let book = model.selectedBookIDs.first { return book }
        let middle = (room.frame.midY - wall.frame.minY) / zoom.enlargement(at: next.value)
        guard middle > height / 2 + Self.padding else { return nil }
        let row = Int((middle - Self.padding) / Self.pitch(zoom))
        guard rows.indices.contains(row) else { return nil }
        return rows[row].slots.min { abs($0.x + Self.margin - width / 2) < abs($1.x + Self.margin - width / 2) }?.item.id
    }

    /// By measure and not by the shelf's name: the shelves that have not been seen yet have no place to go to.
    private func bringToMiddle(_ book: Int64?, in rows: [ShelfRow], _ zoom: ShelfZoom) {
        guard let book, let row = rows.firstIndex(where: { $0.slots.contains { $0.item.id == book } }) else { return }
        position.scrollTo(y: max(0, Self.padding + (Double(row) + 0.5) * Self.pitch(zoom) - height / 2))
    }

    /// Where the books stand, counted from the corner of all the shelves.
    private func stands(_ rows: [ShelfRow], _ zoom: ShelfZoom) -> [Int64: BookJourney.Stand] {
        Dictionary(rows.enumerated().flatMap { index, row in
            row.slots.map { slot in
                (slot.item.id, .init(frame: BookFlightsView.standing(row: index, slot, zoom: zoom, wall: .zero), isCover: slot.item.pose == .cover))
            }
        }) { first, _ in first }
    }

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

    private func open(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}

/// Under the shelves: the book at the pointer, how many covers are still to come, and the distance.
struct ShelfBar: View {
    @Environment(LibraryModel.self) private var model
    let pointer: ShelfPointer
    let leaves: LeafDesk
    @AppStorage(ShelfZoom.key) private var zoom = ShelfZoom.standard

    var body: some View {
        FootBar {
            // It stays while the pointer goes to its button over other books.
            if leaves.book == nil, model.selectedBookIDs.count > 1 {
                ChosenFoot()
            } else if let book = leaves.book ?? pointer.book.flatMap({ model.booksByID[$0] }) {
                Text(book.title).fontWeight(.semibold).lineLimit(1)
                if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary).lineLimit(1) }
                TopicChip(book: book).fixedSize()
                Text("\(book.pages) pages").foregroundStyle(.secondary).fixedSize()
                if let page = leaves.page {
                    Text("p. \(page)").monospacedDigit().fontWeight(.semibold).fixedSize()
                } else {
                    Label("Drag across it, or press Space, to leaf through", systemImage: "book.pages")
                        .foregroundStyle(.secondary).lineLimit(1).layoutPriority(-1)
                }
            } else if let progress = model.covers.progress {
                ProgressView().controlSize(.small)
                Text("Preparing covers: \(progress.done) of \(progress.total)").foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            distance
            // During a search the strip above chooses between the passages and the shelves.
            if !model.isQuerying { ShelvesOrList() }
        }
    }

    private var distance: some View {
        HStack(spacing: 6) {
            Button("Farther", systemImage: "square.grid.4x3.fill") { step(-1) }
                .keyboardShortcut("-")
                .help("The whole library on one wall")
            Slider(value: $zoom, in: 0...1).frame(width: 130).labelsHidden()
                .accessibilityLabel("Distance from the shelves")
                .tint(.secondary)
            Button("Nearer", systemImage: "book.closed.fill") { step(1) }
                .keyboardShortcut("+")
                .help("Covers facing out")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
    }

    private func step(_ direction: Double) {
        zoom = min(max(zoom + direction * ShelfZoom.step, 0), 1)
    }
}
