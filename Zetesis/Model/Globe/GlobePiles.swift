import CoreGraphics
import Foundation
import simd

/// A book as it lies on the globe: a box on a pile. All measures are of a globe one unit from its middle to the sea.
struct GlobeBook: Equatable, Sendable {
    let id: Int64
    let place: GlobePlace
    /// The foot of the book over the sea.
    var base: Double
    let width: Double, height: Double, thickness: Double
    /// How the book lies askew on the one under it, in radians.
    let twist: Double

    var top: Double { base + thickness }

    /// The same book under the pointer: a little larger and out to the front, so that it covers the one in the pile.
    var pulled: GlobeBook {
        let out = GlobePlace(latitude: place.latitude - height * 0.07, longitude: place.longitude), rim = thickness * 0.06
        return GlobeBook(id: id, place: out, base: base - rim, width: width * 1.15, height: height * 1.15, thickness: thickness + 2 * rim, twist: twist)
    }

    /// The same book off its pile, in the hand: larger, and over `height`.
    func lifted(over height: Double) -> GlobeBook {
        GlobeBook(id: id, place: place, base: height + 0.012, width: width * 1.7, height: self.height * 1.7, thickness: thickness * 1.7, twist: 0)
    }
}

/// The books of every country in piles on its land. The piles in the middle of a country are the highest.
struct GlobePiles: Equatable, Sendable {
    /// A book before it has a place, in centimetres.
    struct Volume: Equatable, Sendable {
        let id: Int64, width: Double, height: Double, thickness: Double
    }

    let books: [GlobeBook]
    /// How high each country's piles stand.
    let heights: [String: Double]

    static let empty = GlobePiles(countries: [:]) { _ in [] }
    /// Of the globe to one centimetre of a book.
    private static let centimetre = 0.00074
    private static let askew = 0.16

    /// About how thick a book of so many pages is, in centimetres.
    static func thickness(pages: Int) -> Double { min(max(Double(pages) * 0.007, 0.6), 5) }

    /// - Parameters:
    ///   - shown: the books that are looked for; they lie on top of the others of their pile. Nil for all.
    ///   - spots: where piles can stand in a country, its middle first.
    init(countries: [String: [Volume]], shown: Set<Int64>? = nil, spots: (String) -> [GlobePlace]) {
        var books: [GlobeBook] = [], heights: [String: Double] = [:]
        for (country, volumes) in countries.sorted(by: { $0.key < $1.key }) where !volumes.isEmpty {
            let places = spots(country)
            guard !places.isEmpty else { continue }
            let counts = Self.counts(volumes.count, piles: min(places.count, Int(Double(volumes.count).squareRoot().rounded(.up))))
            var left = volumes[...]
            for (place, count) in zip(places, counts) {
                let pile = Self.pile(Array(left.prefix(count)), shown: shown, at: place)
                left = left.dropFirst(count)
                books += pile
                heights[country] = max(heights[country] ?? 0, pile.last?.top ?? 0)
            }
        }
        (self.books, self.heights) = (books, heights)
    }

    /// How many books each pile has: fewer the farther it is from the first, and none has none.
    static func counts(_ books: Int, piles: Int) -> [Int] {
        guard piles > 0, books >= piles else { return books > 0 ? Array(repeating: 1, count: books) : [] }
        let weights = (0..<piles).map { 1.7 - 1.2 * Double($0) / Double(piles) }, all = weights.reduce(0, +)
        var counts = weights.map { max(Int((Double(books) * $0 / all).rounded(.down)), 1) }
        // What the rounding left over, or took too much, is made good from the middle outwards.
        var n = 0
        while case let left = books - counts.reduce(0, +), left != 0 {
            if left > 0 { counts[n % piles] += 1 } else if counts[n % piles] > 1 { counts[n % piles] -= 1 }
            n += 1
        }
        return counts
    }

    /// The largest lie below.
    private static func pile(_ volumes: [Volume], shown: Set<Int64>?, at place: GlobePlace) -> [GlobeBook] {
        var base = 0.0
        func order(_ one: Volume) -> (Int, Double, Int64) { (shown?.contains(one.id) == true ? 0 : 1, one.width * one.height, one.id) }
        return volumes.sorted { order($0) > order($1) }.map { volume in
            // Always the same for the same book, so that a pile does not stir when it is made again.
            let chance = Double((UInt64(bitPattern: volume.id) &* 0x9E37_79B9_7F4A_7C15) >> 40) / Double(1 << 24)
            let book = GlobeBook(id: volume.id, place: place, base: base, width: volume.width * centimetre, height: volume.height * centimetre,
                                 thickness: volume.thickness * centimetre, twist: (chance * 2 - 1) * askew)
            base = book.top
            return book
        }
    }
}

extension GlobeBook {
    /// How far from the eye the book is along a ray, or nil when the ray passes it by.
    func distance(from eye: SIMD3<Double>, along ray: SIMD3<Double>) -> Double? {
        let up = place.up, right = place.east * cos(twist) + place.north * sin(twist), ahead = simd_cross(up, right)
        let offset = eye - up * (1 + base + thickness / 2)
        var (enters, leaves) = (0.0, Double.infinity)
        for (axis, half) in [(right, width / 2), (ahead, height / 2), (up, thickness / 2)] {
            let from = simd_dot(offset, axis), way = simd_dot(ray, axis)
            guard abs(way) > 1e-12 else { if abs(from) > half { return nil } else { continue } }
            let (a, b) = ((-half - from) / way, (half - from) / way)
            (enters, leaves) = (max(enters, min(a, b)), min(leaves, max(a, b)))
        }
        return enters <= leaves ? enters : nil
    }
}

extension Sequence<GlobeBook> {
    /// Smaller than this, in points, a book is too small to take: a click there means its country.
    private var smallest: Double { 12 }

    /// The book that can be taken at a point of the view.
    func book(at point: CGPoint, camera: GlobeCamera, in size: CGSize) -> Int64? {
        let eye = camera.eye, ray = camera.ray(at: point, in: size), ground = camera.ground(along: ray) ?? .infinity
        guard let (book, away) = compactMap({ book in book.distance(from: eye, along: ray).map { (book, $0) } }).min(by: { $0.1 < $1.1 }),
              away < ground, book.height * camera.scale(at: away, in: size) >= smallest else { return nil }
        return book.id
    }
}
