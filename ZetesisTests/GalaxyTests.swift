import CoreGraphics
import Foundation
import simd
import Testing

struct GalaxyTests {
    @Test("One author written two ways is one person, and a downloader's stamp is nobody")
    func people() {
        #expect(Bonds.people(in: "Tufte, Edward R., 1942-").map(\.key) == ["edward tufte"])
        #expect(Bonds.people(in: "Edward R. Tufte").map(\.key) == ["edward tufte"])
        #expect(Bonds.people(in: "Steven Heller, Louise Fili").map(\.key) == ["heller steven", "fili louise"])
        #expect(Bonds.people(in: "Steven Heller and Seymour Chwast").map(\.name) == ["Steven Heller", "Seymour Chwast"])
        #expect(Bonds.people(in: "z-library.sk, 1lib.sk, z-lib.sk").isEmpty)
        #expect(Bonds.people(in: "Author Unknown").isEmpty)
        #expect(Bonds.people(in: "etc.").isEmpty)
    }

    @Test("An author's books are joined neighbour to neighbour, not each to every other")
    func figure() {
        let places: [Int64: SIMD2<Float>] = [1: [0, 0], 2: [1, 0], 3: [5, 0], 4: [6, 0]]
        let lines = Bonds.figure([4, 1, 3, 2]) { places[$0] }
        #expect(Set(lines.map { Set([$0.from, $0.to]) }) == [[1, 2], [2, 3], [3, 4]])
    }

    @Test("Books that cite the same missing works are tied, and one shared work is not enough")
    func sources() {
        func work(_ id: String, _ books: [Int64]) -> LibraryReport.MissingBook {
            .init(id: id, title: id, author: "", place: "", publisher: "", year: "", count: books.count,
                  books: books.map { .init(book: $0, rowid: 0, page: 1, passage: "") })
        }
        let ties = Bonds.sharedSources([work("a", [1, 2, 3]), work("b", [2, 1]), work("c", [3, 4])], atLeast: 2)
        #expect(ties == [Tie(from: 1, to: 2, weight: 2)])
    }

    @Test("Books tied to each other stand together, and the same library always makes the same sky")
    func layout() {
        let pairs = (0..<12).flatMap { a in (a + 1..<12).map { (a, $0) } }
        let springs = pairs.flatMap { [SkyLayout.Spring(a: $0, b: $1, pull: 1), SkyLayout.Spring(a: $0 + 12, b: $1 + 12, pull: 1)] }
        let homes = [Int](repeating: 0, count: 24)
        let sky = SkyLayout.place(count: 24, homes: homes, springs: springs)
        func mean(_ pairs: [(Int, Int)]) -> Float { pairs.reduce(0) { $0 + simd_distance(sky[$1.0], sky[$1.1]) } / Float(pairs.count) }
        let across = (0..<12).flatMap { a in (12..<24).map { (a, $0) } }
        #expect(sky.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        #expect(mean(pairs) < mean(across) * 0.5)
        #expect(Set(sky).count == 24)
        #expect(sky == SkyLayout.place(count: 24, homes: homes, springs: springs))
    }

    @Test("Zooming keeps what is under the pointer there, and the sky cannot be pushed out of the view")
    func camera() {
        let size = CGSize(width: 800, height: 600), pointer = CGPoint(x: 620, y: 140)
        let before = SkyCamera()
        let under = before.sky(pointer, in: size)
        let after = before.zoomed(by: 3, about: pointer, in: size)
        #expect(after.zoom == 3)
        #expect(simd_distance(after.sky(pointer, in: size), under) < 1e-4)
        let back = after.point(under, in: size)
        #expect(abs(back.x - pointer.x) < 0.01 && abs(back.y - pointer.y) < 0.01)
        #expect(before.zoomed(by: 0.1, about: pointer, in: size).zoom == 1)
        #expect(simd_length(after.moved(by: CGSize(width: 90_000, height: 0), in: size).centre) <= 1)
    }

    @Test("Books on one spot of the flat sky part in depth, tied ones less far than strangers")
    func depth() {
        let spots: [SIMD2<Float>] = [[-1, 0], [-1, 0], [1, 0], [1, 0]]
        let tied = [SkyLayout.Spring(a: 0, b: 1, pull: 0.6)]
        let deep = SkyLayout.depths(of: spots, springs: tied)
        #expect(deep.count == 4 && deep.allSatisfy { $0.isFinite && abs($0) <= 1.5 })
        #expect(deep[0] != deep[1] && deep[2] != deep[3])
        #expect(abs(deep[0] - deep[1]) < abs(deep[2] - deep[3]))
        #expect(deep == SkyLayout.depths(of: spots, springs: tied))
    }

    @Test("Seen from above the deep sky is the flat one, and leaning shows what stands higher and nearer")
    func leaning() {
        let size = CGSize(width: 800, height: 600), at: SIMD2<Float> = [0.3, -0.2]
        let flat = SkyCamera()
        #expect(flat.place(at, depth: 1, in: size).point == flat.point(at, in: size))
        var leant = flat
        leant.tilt = 0.9
        #expect(leant.place(at, depth: 1, in: size).point.y < leant.place(at, depth: -1, in: size).point.y)
        #expect(leant.place([0, 0.5], depth: 0, in: size).scale > leant.place([0, -0.5], depth: 0, in: size).scale)
    }

    @Test("In a leaning sky the book picked is the one drawn under the pointer, not the one that stands there flat")
    func picking() {
        let stars = [Float(1), -1].enumerated().map { Sky.Star(book: Int64($0), at: [0.2, 0.1], deep: $1, cloud: 0, size: 1, fame: 0) }
        let sky = Sky(stars: stars, clouds: [], lines: [:], names: [])
        let size = CGSize(width: 800, height: 600)
        var camera = SkyCamera()
        camera.tilt = 0.9
        for (n, star) in stars.enumerated() {
            let drawn = camera.place(star.at, depth: star.deep, in: size).point
            #expect(sky.star(at: drawn, camera: camera, in: size, within: 9) == n)
        }
        #expect(sky.star(at: CGPoint(x: 5, y: 5), camera: camera, in: size, within: 9) == nil)
    }

    @Test("A book's nearest are the books most like it, never itself")
    func nearest() {
        let matrix = TestVectors.matrix([1: [1, 0, 0, 0], 2: [0.9, 0.1, 0, 0], 3: [0, 0, 1, 0], 4: [0, 0.2, 0.9, 0]], dims: 4)
        let near = Nearby.nearest(in: matrix, count: 1, batch: 3)
        #expect(near.map { $0.map(\.row) } == [[1], [0], [3], [2]])
    }

    @Test("Every book in view gets its cover, however many there are, those nearest the middle first")
    func covers() {
        let stars = (0..<1200).map { n in
            let at = SIMD2<Float>(Float(n % 40) / 60 - 0.33, Float(n / 40) / 60 - 0.25)
            return Sky.Star(book: Int64(n), at: at, deep: 0, cloud: 0, size: 0.5, fame: 0)
        }
        let size = CGSize(width: 2400, height: 1400), camera = SkyCamera().zoomed(by: 2, about: CGPoint(x: 1200, y: 700), in: CGSize(width: 2400, height: 1400))
        let wanted = SkyCovers.wanted(in: Sky(stars: stars, clouds: [], lines: [:], names: []), camera: camera, size: size)
        #expect(wanted.count == 1200)
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let far = wanted.map { n in
            let point = camera.place(stars[n].at, depth: stars[n].deep, in: size).point
            return hypot(point.x - middle.x, point.y - middle.y)
        }
        #expect(zip(far, far.dropFirst()).allSatisfy { $0 <= $1 })
    }
}
