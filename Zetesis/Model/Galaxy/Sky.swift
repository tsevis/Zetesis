import CoreGraphics
import simd

/// The library as a sky: a star for each book, a cloud for each topic, and the lines that tie books.
struct Sky: Sendable {
    struct Star: Sendable {
        let book: Int64
        /// Within a circle of radius 1 about the middle of the sky.
        let at: SIMD2<Float>
        /// Above or below the middle of the sky's thickness, from about -1 to 1.
        let deep: Float
        /// Its topic, as a place in `clouds`.
        let cloud: Int
        /// From 0 to 1, by its pages.
        let size: Float
        /// How many books of the library cite it.
        let fame: Int
    }

    struct Cloud: Sendable {
        let name: String
        let at: SIMD2<Float>
        let deep: Float
        let radius: Float
        let count: Int
    }

    /// A line between two stars, by their places in `stars`. A citation runs from the book that cites.
    struct Line: Sendable {
        let a: Int
        let b: Int
        let weight: Int
        /// What joins them (an author, a tag, a publisher), as a place in `names`.
        let name: Int?
    }

    /// One of a star's lines: its kind and its place among the lines of that kind.
    struct Touch: Sendable {
        let bond: Bond
        let line: Int
    }

    let stars: [Star]
    let clouds: [Cloud]
    let lines: [Bond: [Line]]
    let names: [String]
    /// Where each book's star is in `stars`.
    let places: [Int64: Int]
    /// The lines that end at each star.
    let touching: [[Touch]]

    static let empty = Sky(stars: [], clouds: [], lines: [:], names: [])

    init(stars: [Star], clouds: [Cloud], lines: [Bond: [Line]], names: [String]) {
        (self.stars, self.clouds, self.lines, self.names) = (stars, clouds, lines, names)
        places = Dictionary(stars.enumerated().map { ($1.book, $0) }) { first, _ in first }
        var touching = [[Touch]](repeating: [], count: stars.count)
        for bond in Bond.allCases {
            for (n, line) in (lines[bond] ?? []).enumerated() {
                touching[line.a].append(Touch(bond: bond, line: n))
                touching[line.b].append(Touch(bond: bond, line: n))
            }
        }
        self.touching = touching
    }

    func line(_ touch: Touch) -> Line? { lines[touch.bond].flatMap { $0.indices.contains(touch.line) ? $0[touch.line] : nil } }

    /// The star at the other end of one of a star's lines.
    func other(end touch: Touch, from star: Int) -> Int? { line(touch).map { $0.a == star ? $0.b : $0.a } }

    /// The star drawn nearest a point of the view, if one is within `reach` points of it.
    func star(at point: CGPoint, camera: SkyCamera, in size: CGSize, within reach: CGFloat) -> Int? {
        var best: (star: Int, distance: CGFloat)?
        for (n, star) in stars.enumerated() {
            let drawn = camera.place(star.at, depth: star.deep, in: size).point
            let distance = hypot(drawn.x - point.x, drawn.y - point.y)
            if distance <= reach, distance < best?.distance ?? .infinity { best = (n, distance) }
        }
        return best?.star
    }
}
