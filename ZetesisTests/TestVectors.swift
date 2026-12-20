import Foundation

/// Small vectors, stored the way the engine stores its own (a float32 scale, then int8 components).
enum TestVectors {
    static func matrix(_ vectors: [Int64: [Float]], dims: Int) -> VectorMatrix {
        let rows = vectors.sorted { $0.key < $1.key }.map { (id: $0.key, blob: blob($0.value)) }
        return VectorMatrix(VectorSearch.block(book: 0, stamp: "", rows: rows, dims: dims), dims: dims)
    }

    static func blob(_ vector: [Float]) -> [UInt8] {
        let norm = vector.reduce(0) { $0 + $1 * $1 }.squareRoot()
        let scale = (vector.map { abs($0) }.max() ?? 1) / norm / 127
        let bits = scale.bitPattern
        return (0..<4).map { UInt8(truncatingIfNeeded: bits >> (8 * UInt32($0))) }
            + vector.map { UInt8(bitPattern: Int8(($0 / norm / scale).rounded())) }
    }

    /// One vector per id, each a little off `centre` in its own way.
    static func cloud(_ ids: [Int64], around centre: [Float]) -> [Int64: [Float]] {
        Dictionary(uniqueKeysWithValues: ids.map { id in
            (id, centre.enumerated().map { $1 + Float((Int(id) * (3 + $0 * 2)) % 7) * 0.02 })
        })
    }
}
