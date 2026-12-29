import SwiftUI

/// The long table of the sorting room, photographed. It runs from one side of the window to the other, whatever stands on it.
struct LongTable: View {
    /// How much of the table is seen under what stands on it, with the shade it throws.
    static let under = 74.0
    /// Words beside the things end this much over the table.
    static let clear = 26.0
    private static let size = CGSize(width: 1944, height: 90)

    var body: some View {
        // Wider than any window, so that its ends are never seen.
        RoomPiece(name: "SortingTable").frame(width: Self.size.width * 1.6, height: Self.size.height).fixedSize()
            .frame(width: 0)
            .allowsHitTesting(false)
    }
}
