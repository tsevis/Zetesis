import SwiftUI

/// The rack of duplicates: every book the library has more than once, its copies standing together
/// between two bookends. Pointing at a group brings up what tells the copies apart, and which to keep.
struct DuplicateRack<Strip: View>: View {
    /// What floats over the head of the rack, under the balloon.
    @ViewBuilder let strip: Strip
    @Environment(LibraryModel.self) private var model
    @State private var width = 0.0
    @State private var height = 0.0
    /// The back of the first shelf, which the strip of the room floats over.
    private static var head: Double { RoomStrip<Int, EmptyView>.height + 14 }
    @State private var balloon = CopyBalloonDesk()

    var body: some View {
        let twins = model.twins
        let widths = twins.groups.map { Rack.width(of: model.copies(of: $0), traits: model.covers.traits(for:)) }
        let decks = DuplicateShelving.decks(widths, width: max(width - 2 * Rack.side, 0), gap: Rack.gap)
        ScrollView {
            LazyVStack(spacing: 0) {
                EmptyShelves(floor: Self.head).frame(height: Self.head + ShelfCase.foot)
                ForEach(Array(decks.enumerated()), id: \.element) { index, deck in
                    RackDeck(groups: deck.map { twins.groups[$0] }, balloon: balloon)
                        .onAppear { model.covers.want(keys(deck, twins), shelf: CoverDesk.rackShelf(index)) }
                        .onDisappear { model.covers.want([], shelf: CoverDesk.rackShelf(index)) }
                }
                // Empty shelves down to the foot of the room.
                EmptyShelves(floor: Rack.floor)
                    .frame(height: max(0, height - Self.head - ShelfCase.foot - Double(decks.count) * Rack.deckHeight))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        }
        .scrollClipDisabled()
        .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        .clipped()
        .coordinateSpace(.named(CopyBalloonDesk.space))
        .onScrollPhaseChange { _, phase in if phase != .idle { balloon.close() } }
        .overlay(alignment: .top) { strip }
        .overlay { CopyBalloonLayer(desk: balloon) }
        .overlay {
            if twins.groups.isEmpty {
                ContentUnavailableView("No Duplicates", systemImage: "checkmark.seal",
                                       description: Text("Every book stands here once."))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { RackBar(groups: twins.groups.count) }
        .task(id: model.booksRevision) {
            if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        }
    }

    private func keys(_ deck: [Int], _ twins: Twins) -> [String] {
        deck.flatMap { model.copies(of: twins.groups[$0]).map(\.key) }
    }
}

/// One deck with the groups that stand on it.
private struct RackDeck: View {
    let groups: [LibraryReport.DuplicateGroup]
    let balloon: CopyBalloonDesk

    var body: some View {
        HStack(alignment: .bottom, spacing: Rack.gap) {
            ForEach(groups, id: \.self) { RackGroup(group: $0, balloon: balloon) }
        }
        .padding(.horizontal, Rack.side)
        .frame(maxWidth: .infinity, minHeight: Rack.deckHeight, maxHeight: Rack.deckHeight, alignment: .bottom)
        .background { EmptyShelves(floor: Rack.floor) }
    }
}

/// Under the rack: how much there is to look at, the folder of the copies that were not kept, and their way back.
private struct RackBar: View {
    @Environment(LibraryModel.self) private var model
    let groups: Int

    var body: some View {
        FootBar {
            Text("Books you have more than once: \(groups)").foregroundStyle(.secondary)
            if groups > 0 { KeepAllSuggested() }
            Spacer()
            if model.copiesNotMoved > 0 {
                Label("Some copies could not be moved. They only left the shelves.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if model.keptNotFound > 0 {
                Label("Left as they were, because the copy to keep is not in its place: \(model.keptNotFound)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if !model.setAside.isEmpty { Text("Set aside: \(model.setAside.count)").foregroundStyle(.secondary) }
            if !model.movedAside.isEmpty {
                Button("Show the Folder") { model.asideFolders.forEach { NSWorkspace.shared.open($0) } }
                    .help("The folder “_Duplicates”, with the copies you did not keep")
            }
            if !model.setAside.isEmpty || !model.movedAside.isEmpty {
                Button("Bring Them Back") { model.bringBackCopies() }
                    .help("The copies you did not keep go back to their places and stand on the shelves again")
            }
        }
        .controlSize(.small)
    }
}
