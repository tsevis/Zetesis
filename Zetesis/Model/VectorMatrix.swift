import Accelerate

/// Vectors unpacked to floats for comparing many of them at once. Four times the size of the stored
/// block, so one is made for a computation and then let go.
struct VectorMatrix: Sendable {
    let ids: [Int64]
    let dims: Int
    let values: [Float]
    private let rows: [Int64: Int]

    init(_ block: VectorBlock, dims: Int = VectorSearch.dims) {
        ids = block.ids
        self.dims = dims
        var floats = [Float](repeating: 0, count: block.components.count)
        vDSP.convertElements(of: block.components, to: &floats)
        for (row, scale) in block.scales.enumerated() {
            let range = row * dims..<(row + 1) * dims
            vDSP.multiply(scale, floats[range], result: &floats[range])
        }
        values = floats
        rows = Dictionary(uniqueKeysWithValues: block.ids.enumerated().map { ($1, $0) })
    }

    func row(of id: Int64) -> Int? { rows[id] }

    func vector(_ row: Int) -> ArraySlice<Float> { values[row * dims..<(row + 1) * dims] }

    /// Cosine similarity of each of `queries` (unit vectors, one after the other) with every row:
    /// one run of `ids.count` values per query.
    func similarities(to queries: [Float]) -> [Float] {
        let count = queries.count / dims
        guard count > 0, !ids.isEmpty else { return [] }
        let (rows, columns) = (vDSP_Length(ids.count), vDSP_Length(count))
        // The few queries are turned on their side, not the many rows.
        var upright = [Float](repeating: 0, count: queries.count)
        vDSP_mtrans(queries, 1, &upright, 1, vDSP_Length(dims), columns)
        var byRow = [Float](repeating: 0, count: count * ids.count)
        vDSP_mmul(values, 1, upright, 1, &byRow, 1, rows, columns, vDSP_Length(dims))
        var products = [Float](repeating: 0, count: byRow.count)
        vDSP_mtrans(byRow, 1, &products, 1, columns, rows)
        return products
    }
}
