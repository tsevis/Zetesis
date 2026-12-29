import SwiftUI

/// Cards of the catalogue on the shelves of a bookcase, as a shop shows its postcards. The strip of the room floats over
/// the back of the first shelf, which holds a few words or nothing.
struct CardShelves<Item: Identifiable, Card: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let items: [Item]
    var words: Text?
    @ViewBuilder let card: (Item) -> Card
    @State private var size = CGSize.zero

    private static var margin: Double { 30 }
    private static var gap: Double { 22 }
    private static var narrowest: Double { 212 }
    /// From the top of a shelf to where its cards stand.
    private static var floor: Double { 30 + IndexCard.height }
    private static var strip: Double { RoomStrip<Int, EmptyView>.height }

    var body: some View {
        let columns = max(1, Int((size.width - 2 * Self.margin + Self.gap) / (Self.narrowest + Self.gap)))
        let shelves = stride(from: 0, to: items.count, by: columns).map { Array(items[$0..<min($0 + columns, items.count)]) }
        let pitch = Self.floor + ShelfCase.foot, head = Self.strip + (words == nil ? 14 : 54)
        ScrollView {
            LazyVStack(spacing: 0) {
                saying.frame(height: head + ShelfCase.foot, alignment: .top).background { EmptyShelves(floor: head) }
                ForEach(shelves.indices, id: \.self) { n in
                    shelf(shelves[n], columns: columns).frame(height: pitch, alignment: .top).background { EmptyShelves(floor: Self.floor) }
                }
                // Empty shelves down to the foot of the room.
                EmptyShelves(floor: Self.floor).frame(height: max(0, size.height - head - ShelfCase.foot - Double(shelves.count) * pitch))
            }
        }
        .scrollClipDisabled()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .clipped()
    }

    private var saying: some View {
        Group { if let words { words } else { Color.clear } }
            .font(.system(size: 14, design: .serif)).foregroundStyle(ShelfLook(colorScheme).ink.opacity(0.85))
            .multilineTextAlignment(.center).lineLimit(2)
            .padding(.horizontal, 24).frame(maxWidth: .infinity)
            .frame(height: 36).padding(.top, Self.strip)
    }

    private func shelf(_ cards: [Item], columns: Int) -> some View {
        HStack(alignment: .bottom, spacing: Self.gap) {
            ForEach(cards) { card($0).frame(maxWidth: .infinity) }
            // The last shelf keeps the places of the others.
            ForEach(cards.count..<max(columns, cards.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
        .padding(.horizontal, Self.margin)
        .frame(height: Self.floor, alignment: .bottom)
    }
}
