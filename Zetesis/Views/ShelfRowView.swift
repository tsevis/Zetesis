import SwiftUI

/// The book under the pointer, read by the bar under the shelves. Kept apart from the shelves' own state,
/// so moving the pointer does not lay every shelf out again.
@MainActor @Observable
final class ShelfPointer {
    var book: Int64?
}

/// One shelf, drawn as a single picture: hundreds of separate views would make scrolling stutter.
struct ShelfRowView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let row: ShelfRow
    let level: ShelfZoom.Level
    let rowHeight: Double
    let pointer: ShelfPointer
    let open: (Book) -> Void
    @State private var hovered: Int64?
    @State private var pictures: [Int64: CGImage] = [:]

    /// Room above the books for a raised one and for the number on a match.
    static func headroom(_ level: ShelfZoom.Level) -> Double { level == .wall ? 0 : 20 }
    /// The ledge and the shadow under it.
    static func footroom(_ level: ShelfZoom.Level) -> Double { level == .wall ? 4 : 26 }
    static let labelFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let tileLabelFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private static let raised = 8.0
    private static let badge = Color(.sRGB, red: 1, green: 0.80, blue: 0.30)

    private var floor: Double { Self.headroom(level) + rowHeight }

    var body: some View {
        Canvas { context, size in draw(context, size) }
            .frame(height: floor + Self.footroom(level))
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let point) = phase { hover(row.item(at: point.x)?.id) } else { hover(nil) }
            }
            .gesture(SpatialTapGesture(count: 2).onEnded { tap in
                if let book = book(at: tap.location) { open(book) }
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { select(at: $0.location) })
            .onDrag { NSItemProvider(object: dragged as NSString) }
            .contextMenu { menu }
            .task(id: PictureRequest(row: row, level: level, made: madeCount)) { await loadPictures() }
            .accessibilityChildren {
                ForEach(row.slots, id: \.item.id) { slot in
                    if let book = model.booksByID[slot.item.id] {
                        Button(book.title) { model.selectedBookIDs = [book.id] }
                    }
                }
            }
    }

    // MARK: - Pointer

    private func hover(_ id: Int64?) {
        guard hovered != id else { return }
        // The shelf being left is told after the one being entered: it may clear only its own book.
        if id != nil || pointer.book == hovered { pointer.book = id }
        hovered = id
    }

    private func book(at point: CGPoint) -> Book? { row.item(at: point.x).flatMap { model.booksByID[$0.id] } }

    private func select(at point: CGPoint) {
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

    private var dragged: String { BookDrag.payload(acted.map(\.id)) }

    @ViewBuilder
    private var menu: some View {
        let books = acted
        if books.count == 1, let book = books.first {
            Button("Read") { open(book) }
            Divider()
        }
        if !books.isEmpty {
            Menu("Move to Topic") {
                ForEach(model.topics, id: \.name) { topic in
                    Button(Topic.displayName(topic.name)) { model.setTopic(topic.name, for: books) }
                }
            }
        }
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
        var found = pictures
        for slot in row.slots {
            guard let book = model.booksByID[slot.item.id] else { continue }
            let size: CoverDesk.Size = level != .wall && slot.item.pose == .cover ? .full : .tile
            found[book.id] = await model.covers.picture(book.key, size)
            guard !Task.isCancelled else { return }
        }
        pictures = found
    }

    // MARK: - Drawing

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let look = ShelfLook(colorScheme)
        if level != .wall { drawLedge(context, look, width: size.width) }
        for label in row.labels { drawLabel(context, look, label) }
        for slot in row.slots {
            guard let book = model.booksByID[slot.item.id] else { continue }
            draw(book, slot, in: context)
        }
    }

    private func draw(_ book: Book, _ slot: ShelfRow.Slot, in context: GraphicsContext) {
        let item = slot.item, isSelected = model.selectedBookIDs.contains(item.id)
        let art = BookArt(book: book, traits: model.covers.traits(for: book), picture: pictures[item.id])
        let lift = level == .wall ? 0 : item.id == hovered || isSelected ? Self.raised : 0
        let rect = CGRect(x: slot.x, y: floor - item.height - lift, width: item.width, height: item.height)
        var context = context
        if item.standing == .other { context.opacity = item.id == hovered ? 0.8 : 0.2 }
        switch (level, item.pose) {
        case (.wall, _): art.drawTile(context, in: rect)
        case (_, .cover): art.drawCover(context, in: rect)
        case (_, .spine): art.drawSpine(context, in: rect)
        }
        if isSelected || (level == .wall && item.id == hovered) {
            context.stroke(Path(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5), cornerRadius: 3),
                           with: .color(.accentColor), lineWidth: 3)
        }
        if item.pose == .cover, level != .wall, case .match(let pages) = item.standing, pages > 0 { drawBadge(context, pages, on: rect) }
    }

    private func drawBadge(_ context: GraphicsContext, _ pages: Int, on rect: CGRect) {
        let text = context.resolve(Text(pages, format: .number).font(.system(size: 11, weight: .bold)).foregroundStyle(.black))
        let width = text.measure(in: CGSize(width: 100, height: 20)).width + 12
        let place = CGRect(x: rect.maxX - width - 2, y: rect.minY - 9, width: width, height: 18)
        context.fill(Path(roundedRect: place, cornerRadius: 9), with: .color(Self.badge))
        context.draw(text, at: CGPoint(x: place.midX, y: place.midY))
    }

    private func drawLabel(_ context: GraphicsContext, _ look: ShelfLook, _ label: ShelfRow.Label) {
        let isTile = level == .wall
        let font = Font(isTile ? Self.tileLabelFont : Self.labelFont)
        let text = context.resolve(Text(label.text).font(font).foregroundStyle(look.ink.opacity(0.85)))
        let line = text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity)).height
        let y = isTile ? floor - (rowHeight + line) / 2 : floor - line - 8
        // A hair wider than measured, or rounding would cut the last letter.
        context.draw(text, in: CGRect(x: label.x, y: y, width: label.width + 1, height: line))
    }

    private func drawLedge(_ context: GraphicsContext, _ look: ShelfLook, width: CGFloat) {
        let full = CGRect(x: -ShelfView.margin, y: floor, width: width + 2 * ShelfView.margin, height: 0)
        let shade = full.offsetBy(dx: 0, dy: 8)
        context.fill(Path(CGRect(x: shade.minX, y: shade.minY, width: shade.width, height: 18)), with: .linearGradient(
            Gradient(colors: [.black.opacity(0.20), .clear]), startPoint: shade.origin,
            endPoint: CGPoint(x: shade.minX, y: shade.minY + 18)))
        context.fill(Path(CGRect(x: full.minX, y: floor, width: full.width, height: 3)), with: .color(look.ledge))
        context.fill(Path(CGRect(x: full.minX, y: floor + 3, width: full.width, height: 6)), with: .color(look.lip))
    }
}
