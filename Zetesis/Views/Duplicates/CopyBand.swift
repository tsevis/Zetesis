import SwiftUI

/// The band round copies of one book that stand together on an ordinary shelf: a strip of yellow tape
/// with their number on it. A copy whose others stand on another shelf wears one alone.
struct CopyBand: Hashable {
    /// The group's place among the library's groups of copies.
    let group: Int
    /// How many copies the group has, here and elsewhere.
    let copies: Int
    /// The tape, and the books it goes round, in the shelf's own measure.
    let tape, books: CGRect

    static let height = 15.0
    /// The tape's middle above the ledge, on books tall enough for it.
    private static let rise = 34.0

    static func all(in row: ShelfRow, twins: Twins, floor: Double) -> [CopyBand] {
        var bands: [CopyBand] = [], run: [ShelfRow.Slot] = [], group: Int?
        func close() {
            guard let group, let first = run.first, let last = run.last, twins.groups.indices.contains(group) else { return }
            let tall = run.map(\.item.height).max() ?? 0, short = run.map(\.item.height).min() ?? 0
            let middle = floor - min(rise, short * 0.45)
            let wide = last.x + last.item.width - first.x
            bands.append(CopyBand(group: group, copies: twins.groups[group].books.count,
                                  tape: CGRect(x: first.x - 1.5, y: middle - height / 2, width: wide + 3, height: height),
                                  books: CGRect(x: first.x, y: floor - tall, width: wide, height: tall)))
        }
        for slot in row.slots {
            let its = twins.groupOf[slot.item.id]
            if its != group {
                close()
                (run, group) = ([], its)
            }
            if its != nil { run.append(slot) }
        }
        close()
        return bands
    }

    func draw(in context: GraphicsContext, tape colour: Color) {
        context.fill(Path(tape.offsetBy(dx: 0, dy: 1.5)), with: .color(.black.opacity(0.25)))
        context.fill(Path(tape), with: .color(colour))
        context.fill(Path(CGRect(x: tape.minX, y: tape.minY, width: tape.width, height: 1.5)), with: .color(.white.opacity(0.35)))
        context.fill(Path(CGRect(x: tape.minX, y: tape.maxY - 1.5, width: tape.width, height: 1.5)), with: .color(.black.opacity(0.18)))
        let text = context.resolve(Text(verbatim: "×\(copies)").font(.system(size: 10.5, weight: .heavy)).foregroundStyle(.black.opacity(0.85)))
        if text.measure(in: CGSize(width: 100, height: 20)).width + 4 <= tape.width {
            context.draw(text, at: CGPoint(x: tape.midX, y: tape.midY))
        }
    }
}
