import Foundation

/// A book as it stands on a shelf, with its size in points.
struct ShelfItem: Hashable, Sendable, Identifiable {
    enum Pose: Hashable, Sendable {
        case spine
        /// Turned to show its cover.
        case cover
    }

    /// Where the book stands in a search.
    enum Standing: Hashable, Sendable {
        case idle
        case match(pages: Int)
        case other
    }

    let id: Int64
    let pose: Pose
    let standing: Standing
    let width: Double
    let height: Double
}

struct ShelfSection: Hashable, Sendable {
    /// Written on the shelf before the books; nil for none.
    let name: String?
    let items: [ShelfItem]
}

/// One shelf: books and topic names, each with its place from the left.
struct ShelfRow: Hashable, Sendable, Identifiable {
    struct Slot: Hashable, Sendable {
        let item: ShelfItem
        let x: Double
    }

    struct Label: Hashable, Sendable {
        let text: String
        let x: Double
        let width: Double
    }

    let id: Int
    let slots: [Slot]
    let labels: [Label]

    /// The book at `x`; books that touch leave no gap between them to miss.
    func item(at x: Double) -> ShelfItem? {
        slots.last { $0.x <= x && x < $0.x + $0.item.width }?.item
    }
}

struct ShelfLayout {
    /// Space after a spine, around a cover among spines, and before a topic's name.
    let spineGap, coverGap, sectionGap: Double
    /// Full rows reach the right end: the space left over is shared out between the books.
    let isJustified: Bool
    static let labelGap = 10.0

    func rows(_ sections: [ShelfSection], width: Double, labelWidth: (String) -> Double) -> [ShelfRow] {
        var rows: [ShelfRow] = [], slots: [ShelfRow.Slot] = [], labels: [ShelfRow.Label] = []
        var end = 0.0  // right edge of what stands on the row so far
        var gap = 0.0  // space owed before the next book

        func flush(isFull: Bool) {
            guard !slots.isEmpty || !labels.isEmpty else { return }
            let row = ShelfRow(id: rows.count, slots: slots, labels: labels)
            rows.append(isFull && isJustified ? justified(row, slack: width - end) : row)
            (slots, labels, end, gap) = ([], [], 0, 0)
        }

        for section in sections {
            guard let first = section.items.first else { continue }
            if let name = section.name {
                let wide = min(labelWidth(name), width / 2)
                let start = end > 0 ? end + sectionGap : 0
                // A name never ends a shelf with its books on the next one.
                if start + wide + Self.labelGap + first.width > width { flush(isFull: false) }
                let x = end > 0 ? start : 0
                labels.append(.init(text: name, x: x, width: wide))
                (end, gap) = (x + wide, Self.labelGap)
            }
            for item in section.items {
                let before = max(gap, slots.isEmpty ? 0 : space(around: item))
                if end + before + item.width > width, !slots.isEmpty || !labels.isEmpty { flush(isFull: true) }
                let x = slots.isEmpty && labels.isEmpty ? 0 : end + before
                slots.append(.init(item: item, x: x))
                (end, gap) = (x + item.width, space(around: item))
            }
        }
        flush(isFull: false)
        return rows
    }

    private func space(around item: ShelfItem) -> Double { item.pose == .cover ? coverGap : spineGap }

    private func justified(_ row: ShelfRow, slack: Double) -> ShelfRow {
        guard row.slots.count > 1, slack > 0 else { return row }
        let share = slack / Double(row.slots.count - 1)
        let slots = row.slots.enumerated().map { ShelfRow.Slot(item: $1.item, x: $1.x + Double($0) * share) }
        let labels = row.labels.map { label in
            let before = row.slots.count { $0.x < label.x }
            return ShelfRow.Label(text: label.text, x: label.x + Double(before) * share, width: label.width)
        }
        return ShelfRow(id: row.id, slots: slots, labels: labels)
    }
}
