import Foundation
import simd

/// The shade that every pile throws on the globe: a soft patch under it, longer the higher it stands, away from the light.
struct GlobeShades: Sendable {
    private(set) var points: [SIMD3<Float>] = [], places: [SIMD2<Float>] = []
    private(set) var corners: [UInt32] = []

    /// How far over the land it lies, so that the two are not taken for one.
    private static let lift = 0.0009
    /// How far the shade reaches beside the books, and how far it is thrown, for the height of the pile.
    private static let edge = 0.0055, thrown = 0.5, spread = 0.32
    /// The shade of a higher pile is as that of one so high, or it would cover the land.
    private static let highest = 0.03

    /// - Parameter side: where the light comes from: -1 from the left, 1 from the right. It always comes from above, too.
    init(_ books: [GlobeBook], side: Double) {
        for pile in Dictionary(grouping: books, by: \.place).values {
            guard let place = pile.first?.place else { continue }
            let top = min(pile.map(\.top).max() ?? 0, Self.highest), reach = Self.edge + top * Self.spread
            let (half, tall) = ((pile.map(\.width).max() ?? 0) / 2 + reach, (pile.map(\.height).max() ?? 0) / 2 + reach)
            let middle = place.up * (1 + Self.lift) + (place.east * -side - place.north * 0.7) * (top * Self.thrown)
            let first = UInt32(points.count)
            for (x, y) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] {
                points.append(SIMD3<Float>(middle + place.east * (x * half) + place.north * (y * tall)))
                places.append(SIMD2(Float(x + 1) / 2, Float(1 - y) / 2))
            }
            corners += [first, first + 1, first + 2, first, first + 2, first + 3]
        }
    }
}
