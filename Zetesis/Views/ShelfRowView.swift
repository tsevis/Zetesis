import SwiftUI

/// The book under the pointer, read by the bar under the shelves. Kept apart from the shelves' own state,
/// so moving the pointer does not lay every shelf out again.
@MainActor @Observable
final class ShelfPointer {
    var book: Int64?
}

/// Where a shelf is, kept without drawing anything again while it scrolls.
@MainActor
final class ShelfPlace {
    var frame = CGRect.zero
    /// How large what stands there is seen.
    var scale = 1.0
}

/// The covers of a shelf, kept as long as it is on show. Not observed: the shelf counts the times others came.
@MainActor
private final class ShelfPictures {
    var all: [Int64: CGImage] = [:]
}

/// One shelf, drawn as a single picture: hundreds of separate views would make scrolling stutter.
struct ShelfRowView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(LeafDesk.self) private var leaves
    @Environment(BookFlights.self) private var flights: BookFlights?
    @Environment(BookJourney.self) private var journey: BookJourney?
    @Environment(CopyBalloonDesk.self) private var balloon: CopyBalloonDesk?
    let row: ShelfRow
    let level: ShelfZoom.Level
    let rowHeight: Double
    let pointer: ShelfPointer
    let open: (Book) -> Void
    @State private var hovered: Int64?
    @State private var pictures = ShelfPictures()
    /// How many times covers came that the shelf was drawn without.
    @State private var arrivals = 0
    @State private var place = ShelfPlace()

    /// Room above the books for a raised one and for the number on a match.
    static func headroom(_ level: ShelfZoom.Level) -> Double { level == .wall ? 0 : 20 }
    /// The rest of the board they stand on.
    static func footroom(_ level: ShelfZoom.Level) -> Double { level == .wall ? 4 : ShelfCase.foot }
    static let labelFont = serif(13)
    /// On either side of a topic's name, on its plate.
    static let platePadding = 13.0
    static let tileLabelFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private static let raised = 8.0

    private static func serif(_ size: Double) -> NSFont {
        let plain = NSFont.systemFont(ofSize: size, weight: .semibold)
        return plain.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? plain
    }

    private static let badge = House.accent

    private var floor: Double { Self.headroom(level) + rowHeight }

    /// What the drawing depends on. Read in `body` and handed to the canvas: a change of something
    /// that only the canvas reads does not draw the shelf again.
    private struct Scene {
        let books: [Int64: (book: Book, traits: CoverTraits)]
        let pictures: [Int64: CGImage]
        let arrivals: Int
        let selected: Set<Int64>
        let hovered: Int64?
        /// Off the shelf, being leafed through.
        let taken: Int64?
        /// Still on their way here from a cart or from the library: their places stay empty.
        let inAir: Set<Int64>
        /// Copies of one book that stand together here, held by a band.
        let bands: [CopyBand]
        /// Books with notes in them: they wear a slip of yellow paper.
        let noted: Set<Int64>
    }

    private var scene: Scene {
        let books = row.slots.compactMap { model.booksByID[$0.item.id] }
        return Scene(books: Dictionary(books.map { ($0.id, ($0, model.covers.traits(for: $0))) }) { first, _ in first },
                     pictures: known(books), arrivals: arrivals, selected: model.selectedBookIDs, hovered: hovered, taken: leaves.book?.id,
                     inAir: (flights?.inAir ?? []).union(journey?.onTheWay ?? []), bands: bands,
                     noted: Set(books.filter { model.noteDesk.notes[$0.key] != nil }.map(\.id)))
    }

    /// The covers at hand: who comes back to the shelves finds them as they were, and not first bare.
    private func known(_ books: [Book]) -> [Int64: CGImage] {
        let missing = Set(books.map(\.id)).subtracting(pictures.all.keys)
        for slot in row.slots where missing.contains(slot.item.id) {
            if let book = model.booksByID[slot.item.id], let picture = model.covers.cached(book.key, size(of: slot)) { pictures.all[book.id] = picture }
        }
        return pictures.all
    }

    private func size(of slot: ShelfRow.Slot) -> CoverDesk.Size { level != .wall && slot.item.pose == .cover ? .full : .tile }

    /// No bands on the wall, where a book is a tile, nor while a search picks books out.
    private var bands: [CopyBand] {
        level == .wall || model.isQuerying ? [] : CopyBand.all(in: row, twins: model.twins, floor: floor)
    }

    var body: some View {
        let scene = scene, look = ShelfLook(colorScheme)
        Canvas { context, size in draw(scene, look, context, size) }
            .frame(height: floor + Self.footroom(level))
            .padding(.trailing, -ShelfView.gutter)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(LeafDesk.space)) } action: { place.frame = $0 }
            .gesture(DragGesture(minimumDistance: LeafDesk.slack).onChanged(leaf).onEnded { _ in leaves.letGo() })
            .onChange(of: leaves.asked) { openAsked() }
            .overlay { if leaves.isFiling { BookHandle(ids: acted.map(\.id)) } }
            .onContinuousHover { phase in
                if case .active(let point) = phase { hover(item(at: point)?.id) } else { hover(nil) }
                if case .active(let point) = phase { speak(at: point) } else { balloon?.leave() }
            }
            .gesture(SpatialTapGesture(count: 2).onEnded { tap in
                if let book = book(at: tap.location) { open(book) }
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { select(at: $0.location) })
            .contextMenu { menu }
            .task(id: PictureRequest(row: row, level: level, made: madeCount)) { await loadPictures() }
            .accessibilityChildren {
                ForEach(row.slots, id: \.item.id) { slot in
                    if let book = model.booksByID[slot.item.id] {
                        Button { model.selectedBookIDs = [book.id] } label: {
                            Text(verbatim: [book.title, book.author].filter { !$0.isEmpty }.joined(separator: ", "))
                        }
                        .accessibilityAddTraits(model.selectedBookIDs.contains(book.id) ? .isSelected : [])
                        .accessibilityAction(named: Text("Read")) { open(book) }
                    }
                }
            }
    }

    // MARK: - Pointer

    private func hover(_ id: Int64?) {
        guard hovered != id, !leaves.isHeld else { return }
        // The shelf being left is told after the one being entered: it may clear only its own book.
        if id != nil || pointer.book == hovered { pointer.book = id }
        hovered = id
    }

    /// The pointer on a band brings up what tells its copies apart; it stays while the pointer is on them.
    private func speak(at point: CGPoint) {
        guard let balloon else { return }
        let at = CGPoint(x: point.x - ShelfView.margin, y: point.y)
        let isUp = { (band: CopyBand) in balloon.shown?.group == model.twins.groups[band.group] }
        guard let band = bands.first(where: { $0.tape.contains(at) || ($0.books.contains(at) && isUp($0)) }),
              model.twins.groups.indices.contains(band.group) else { return balloon.leave() }
        let origin = CGPoint(x: place.frame.minX + ShelfView.margin, y: place.frame.minY)
        balloon.point(at: model.twins.groups[band.group], anchor: band.books.offsetBy(dx: origin.x, dy: origin.y),
                      tail: origin.x + at.x)
    }

    /// A menu or a key asked for a book that stands here.
    private func openAsked() {
        guard let id = leaves.asked, let slot = row.slots.first(where: { $0.item.id == id }), let book = model.booksByID[id] else { return }
        leaves.open(book, at: place(of: slot), model: model)
    }

    private func place(of slot: ShelfRow.Slot) -> LeafDesk.Place {
        LeafDesk.Place(frame: standing(slot), isSpine: slot.item.pose == .spine, isOnLedge: level != .wall)
    }

    /// A book dragged across is leafed through where it stands.
    private func leaf(_ drag: DragGesture.Value) {
        guard let id = item(at: drag.startLocation)?.id, let slot = row.slots.first(where: { $0.item.id == id }),
              let book = model.booksByID[id] else { return }
        hovered = nil
        leaves.drag(from: drag.startLocation, by: drag.translation.width, over: book,
                    at: place(of: slot), model: model)
    }

    /// Where a book stands among all the shelves.
    private func standing(_ slot: ShelfRow.Slot) -> CGRect {
        CGRect(x: place.frame.minX + ShelfView.margin + slot.x, y: place.frame.minY + floor - slot.item.height,
               width: slot.item.width, height: slot.item.height)
    }

    private func item(at point: CGPoint) -> ShelfItem? { row.item(at: point.x - ShelfView.margin) }

    private func book(at point: CGPoint) -> Book? { item(at: point).flatMap { model.booksByID[$0.id] } }

    private func select(at point: CGPoint) {
        leaves.close()
        // A click on a band says what the pointer says by resting on it.
        if bands.contains(where: { $0.tape.contains(CGPoint(x: point.x - ShelfView.margin, y: point.y)) }) { speak(at: point) }
        guard let book = book(at: point) else { return model.selectedBookIDs = [] }
        if NSEvent.modifierFlags.contains(.command) {
            model.selectedBookIDs = model.selectedBookIDs.symmetricDifference([book.id])
        } else {
            model.selectedBookIDs = [book.id]
        }
    }

    /// The selection when the pointer is on it, otherwise the one book under the pointer.
    private var acted: [Book] {
        guard let hovered, let book = model.booksByID[hovered] else { return [] }
        return model.selectedBookIDs.contains(hovered) ? model.selectedBooks : [book]
    }

    @ViewBuilder
    private var menu: some View {
        let books = acted
        if books.count == 1, let book = books.first {
            OpenBookButtons(book: book, read: { open(book) }, leaf: { leaves.asked = book.id })
            AuthorButtons(book: book)
            Divider()
        }
        FilingMenus(books: books)
        PaperOrBookButton(books: books)
    }

    // MARK: - Pictures

    private struct PictureRequest: Hashable {
        let row: ShelfRow
        let level: ShelfZoom.Level
        let made: Int
    }

    /// Covers of this row known so far, so the row asks again when more of them are made.
    private var madeCount: Int {
        row.slots.count { slot in model.booksByID[slot.item.id].map { model.covers.traits[$0.key] != nil } ?? false }
    }

    private func loadPictures() async {
        if let library = model.library { model.noteDesk.read(row.slots.compactMap { model.booksByID[$0.item.id] }, in: library) }
        let asked = row.slots.compactMap { slot in model.booksByID[slot.item.id].map { (id: slot.item.id, key: $0.key, size: size(of: slot)) } }
        let covers = model.covers
        // Side by side: a shelf of forty books would else come one book after another.
        let found = await withTaskGroup(of: (Int64, CGImage?).self) { group in
            for one in asked { group.addTask { (one.id, await covers.picture(one.key, one.size)) } }
            var found: [Int64: CGImage] = [:]
            for await (book, picture) in group { found[book] = picture }
            return found
        }
        guard !Task.isCancelled else { return }
        let isNew = found.contains { pictures.all[$0.key] !== $0.value }
        pictures.all = found
        if isNew { arrivals += 1 }
    }

    // MARK: - Drawing

    private func draw(_ scene: Scene, _ look: ShelfLook, _ context: GraphicsContext, _ size: CGSize) {
        if level != .wall { ShelfCase.draw(in: context, size: size, floor: floor, colorScheme) }
        // The canvas is as wide as the window, so the ledge reaches its sides; the books keep a margin.
        var context = context
        context.translateBy(x: ShelfView.margin, y: 0)
        if level != .wall {
            ShelfCase.ghosts(row.slots.filter { $0.item.standing == .other && $0.item.id != scene.hovered }.map(spot), in: context, colorScheme)
            ShelfCase.shade(shading(scene), in: context, colorScheme)
        }
        for label in row.labels { drawLabel(context, look, label) }
        if level != .wall { SpineLetters.prepare(letterings(scene, context.environment.displayScale)) }
        for slot in row.slots where slot.item.id != scene.taken && !scene.inAir.contains(slot.item.id) {
            draw(slot, scene, in: context)
        }
        for band in scene.bands { band.draw(in: context, tape: Paper.sheet[0]) }
    }

    private func letterings(_ scene: Scene, _ scale: Double) -> [SpineLetters.Style] {
        row.slots.compactMap { slot in
            guard slot.item.pose == .spine, slot.item.standing != .other, let (book, traits) = scene.books[slot.item.id] else { return nil }
            return BookArt(book: book, traits: traits, picture: nil).lettering(on: spot(slot).size, scale: scale)
        }
    }

    /// What throws a shade: the books in their places, and the plates between them. A book in hand and one that a search
    /// passed over throw none.
    private func shading(_ scene: Scene) -> [CGRect] {
        let books = row.slots.filter { slot in
            let id = slot.item.id
            return slot.item.standing != .other && id != scene.taken && id != scene.hovered && !scene.selected.contains(id) && !scene.inAir.contains(id)
        }
        return books.map(spot) + row.labels.map(plate)
    }

    private func spot(_ slot: ShelfRow.Slot) -> CGRect {
        CGRect(x: slot.x, y: floor - slot.item.height, width: slot.item.width, height: slot.item.height)
    }

    private func draw(_ slot: ShelfRow.Slot, _ scene: Scene, in context: GraphicsContext) {
        guard let (book, traits) = scene.books[slot.item.id] else { return }
        let item = slot.item, isSelected = scene.selected.contains(item.id), hovered = scene.hovered
        let art = BookArt(book: book, traits: traits, picture: scene.pictures[item.id])
        let lift = level == .wall ? 0 : item.id == hovered || isSelected ? Self.raised : 0
        let rect = CGRect(x: slot.x, y: floor - item.height - lift, width: item.width, height: item.height)
        var context = context
        if item.standing == .other, item.id != hovered {
            guard level == .wall else { return }
            context.opacity = 0.2
        }
        switch (level, item.pose) {
        case (.wall, _): art.drawTile(context, in: rect)
        case (_, .cover): art.drawCover(context, in: rect)
        case (_, .spine): art.drawSpine(context, in: rect)
        }
        if isSelected || (level == .wall && item.id == hovered) {
            context.stroke(Path(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5), cornerRadius: 3),
                           with: .color(House.accent), lineWidth: 3)
        }
        if item.pose == .cover, level != .wall, case .match(let pages) = item.standing, pages > 0 { drawBadge(context, pages, on: rect) }
        guard scene.noted.contains(item.id) else { return }
        switch (level, item.pose) {
        case (.wall, _): NoteFlag.drawCorner(context, on: rect)
        case (_, .cover): NoteFlag.drawNote(context, on: rect)
        case (_, .spine): NoteFlag.drawTab(context, on: rect)
        }
    }

    private func drawBadge(_ context: GraphicsContext, _ pages: Int, on rect: CGRect) {
        let text = context.resolve(Text(pages, format: .number).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white))
        let width = text.measure(in: CGSize(width: 100, height: 20)).width + 12
        let place = CGRect(x: rect.maxX - width - 2, y: rect.minY - 9, width: width, height: 18)
        context.fill(Path(roundedRect: place, cornerRadius: 9), with: .color(Self.badge))
        context.draw(text, at: CGPoint(x: place.midX, y: place.midY))
    }

    private func drawLabel(_ context: GraphicsContext, _ look: ShelfLook, _ label: ShelfRow.Label) {
        let isTile = level == .wall
        let font = Font(isTile ? Self.tileLabelFont : Self.labelFont)
        let text = context.resolve(Text(label.text).font(font).foregroundStyle(isTile ? look.ink.opacity(0.85) : Paper.ink))
        let line = text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity)).height
        let padding = isTile ? 0 : Self.platePadding, card = plate(label)
        if !isTile { NamePlate.draw(in: context, over: card) }
        let y: CGFloat = isTile ? self.floor - (rowHeight + line) / 2 : card.midY - line / 2
        // A hair wider than measured, or rounding would cut the last letter.
        context.draw(text, in: CGRect(x: label.x + padding, y: y, width: label.width - 2 * padding + 1, height: line))
    }

    private func plate(_ label: ShelfRow.Label) -> CGRect {
        CGRect(x: label.x, y: floor - NamePlate.height, width: label.width, height: NamePlate.height)
    }
}
