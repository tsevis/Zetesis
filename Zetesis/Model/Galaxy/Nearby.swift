/// The books most like each book, by their vectors.
enum Nearby {
    struct Near: Equatable, Sendable {
        /// The other book's row in the matrix.
        let row: Int
        let score: Float
    }

    /// For every row its `count` nearest other rows, the nearest first. Compared `batch` rows at a
    /// time: all at once would take a square of the library in memory.
    static func nearest(in matrix: VectorMatrix, count: Int, batch: Int = 128) -> [[Near]] {
        let rows = matrix.ids.count
        guard rows > 1, count > 0, batch > 0 else { return matrix.ids.map { _ in [] } }
        var found: [[Near]] = []
        found.reserveCapacity(rows)
        for start in stride(from: 0, to: rows, by: batch) {
            let end = min(start + batch, rows)
            let scores = matrix.similarities(to: Array(matrix.values[start * matrix.dims..<end * matrix.dims]))
            for row in start..<end {
                found.append(best(count, of: scores[(row - start) * rows..<(row - start + 1) * rows], except: row))
            }
        }
        return found
    }

    private static func best(_ count: Int, of scores: ArraySlice<Float>, except own: Int) -> [Near] {
        var kept: [Near] = []
        for (row, score) in scores.enumerated() where row != own {
            guard kept.count < count || score > kept[kept.count - 1].score else { continue }
            let place = kept.firstIndex { score > $0.score } ?? kept.count
            kept.insert(Near(row: row, score: score), at: place)
            if kept.count > count { kept.removeLast() }
        }
        return kept
    }
}
