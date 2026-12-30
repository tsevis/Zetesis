import Foundation
import simd

/// The books of the globe as one body, so that thousands are drawn as fast as one. Of each the five sides that can be
/// seen: the cover, the back, and the paper on the other three. Most lie with their back to the foot of the view.
struct GlobeMesh: Sendable {
    /// What a book shows: the part of the sheet of all covers that is its own, and the colour of its binding.
    struct Dress: Sendable {
        /// From the left foot to the right top of its cover on the sheet; nil while it has none, and the cover is plain.
        let cover: (low: SIMD2<Float>, high: SIMD2<Float>)?
        let colour: SIMD3<Float>
    }

    private(set) var points: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = []
    private(set) var sheet: [SIMD2<Float>] = [], colours: [SIMD4<Float>] = []
    private(set) var corners: [UInt32] = []

    private static let sides = 5
    private static let paper = SIMD3<Float>(0.80, 0.76, 0.68)

    /// - Parameter blank: a point of the sheet that is white, for the sides that have only a colour.
    init(_ books: [GlobeBook], blank: SIMD2<Float>, dress: (Int64) -> Dress) {
        for book in books { add(book, dress(book.id), blank) }
    }

    /// Which book, in the order given, a triangle belongs to.
    static func book(ofTriangle n: Int) -> Int { n / (sides * 2) }

    private mutating func add(_ book: GlobeBook, _ dress: Dress, _ blank: SIMD2<Float>) {
        let (up, east, north) = (book.place.up, book.place.east, book.place.north)
        let right = east * cos(book.twist) + north * sin(book.twist), ahead = north * cos(book.twist) - east * sin(book.twist)
        func corner(_ x: Double, _ y: Double, _ z: Double) -> SIMD3<Double> {
            up * (1 + z) + right * (x * book.width / 2) + ahead * (y * book.height / 2)
        }
        let (foot, top) = (book.base, book.top)
        // Each side from its left foot round to its left top, as it is seen from outside.
        let cover = [corner(-1, -1, top), corner(1, -1, top), corner(1, 1, top), corner(-1, 1, top)]
        if let own = dress.cover {
            let places = [own.low, SIMD2(own.high.x, own.low.y), own.high, SIMD2(own.low.x, own.high.y)]
            side(cover, up, places, SIMD3(repeating: 1))
        } else {
            side(cover, up, Array(repeating: blank, count: 4), dress.colour)
        }
        let plain = Array(repeating: blank, count: 4)
        side([corner(-1, 1, foot), corner(-1, -1, foot), corner(-1, -1, top), corner(-1, 1, top)], -right, plain, dress.colour)
        side([corner(-1, -1, foot), corner(1, -1, foot), corner(1, -1, top), corner(-1, -1, top)], -ahead, plain, book.id % 4 == 0 ? Self.paper : dress.colour)
        side([corner(1, -1, foot), corner(1, 1, foot), corner(1, 1, top), corner(1, -1, top)], right, plain, Self.paper)
        side([corner(1, 1, foot), corner(-1, 1, foot), corner(-1, 1, top), corner(1, 1, top)], ahead, plain, Self.paper)
    }

    private mutating func side(_ four: [SIMD3<Double>], _ normal: SIMD3<Double>, _ places: [SIMD2<Float>], _ colour: SIMD3<Float>) {
        let first = UInt32(points.count)
        points += four.map { SIMD3<Float>($0) }
        normals += Array(repeating: SIMD3<Float>(normal), count: 4)
        sheet += places
        colours += Array(repeating: SIMD4(colour, 1), count: 4)
        corners += [first, first + 1, first + 2, first, first + 2, first + 3]
    }
}
