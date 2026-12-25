import Foundation
import simd

/// Where the books stand: tied books are drawn together, all books push each other apart, and each
/// keeps near the others of its topic. The same library always gives the same sky.
enum SkyLayout {
    /// Two books (by their place in the list) that pull at each other.
    struct Spring: Hashable, Sendable {
        let a: Int
        let b: Int
        let pull: Float
    }

    /// The forces, in units of the distance two neighbours keep.
    struct Forces: Sendable {
        var spring: Float = 0.4
        /// Books nearer than this push each other apart.
        var reach: Float = 3
        var push: Float = 0.45
        /// Towards the middle of the book's own topic.
        var home: Float = 0.1
        /// Topics push each other apart, so each is a cloud of its own.
        var apart: Float = 4
        /// Towards the middle of the sky, and harder the farther out: a group of books tied only to
        /// each other would drift off and leave the rest a dot in the distance.
        var gravity: Float = 0.006
        /// The farthest a book moves in the first round; the moves shrink to `rest`.
        var stride: Float = 3
        var rest: Float = 0.02
    }

    private static let goldenAngle: Float = 2.399_963

    /// A place for each of `count` books, the whole within a circle of radius 1. `homes` gives each
    /// book's topic as a number from 0.
    static func place(count: Int, homes: [Int], springs: [Spring], forces: Forces = Forces(),
                      seed: UInt64 = 7, rounds: Int = 240) -> [SIMD2<Float>] {
        guard count > 0, homes.count == count else { return [] }
        let groups = (homes.max() ?? 0) + 1
        var members = [[Int]](repeating: [], count: groups)
        for (book, home) in homes.enumerated() { members[home].append(book) }
        var at = start(count: count, members: members, seed: seed)
        for round in 0..<max(rounds, 1) {
            let cooling = 1 - Float(round) / Float(max(rounds, 1))
            var move = [SIMD2<Float>](repeating: .zero, count: count)
            pull(springs, at: at, by: forces.spring, into: &move)
            gather(members, at: at, forces: forces, into: &move)
            spread(at, forces: forces, into: &move)
            let limit = forces.rest + forces.stride * cooling * cooling
            let wide = Float(count).squareRoot()
            for book in 0..<count {
                let step = move[book] - at[book] * (forces.gravity * (1 + simd_length_squared(at[book]) / (wide * wide)))
                let length = simd_length(step)
                at[book] += length > limit ? step * (limit / length) : step
            }
        }
        return fitted(at)
    }

    /// How far apart in depth two books that stand on one spot keep, and how hard they are pushed to it.
    private static let layer: Float = 0.5
    private static let lift: Float = 0.03
    private static let depthSpring: Float = 0.2
    private static let depthGravity: Float = 0.01

    /// A depth for each book of a sky already laid flat, from -1 to 1 for nearly all: tied books keep
    /// near each other in depth too, and books that crowd one spot of the flat sky part above and below.
    static func depths(of at: [SIMD2<Float>], springs: [Spring], seed: UInt64 = 7, rounds: Int = 90) -> [Float] {
        guard !at.isEmpty else { return [] }
        var dice = SkyDice(seed: seed &+ 1)
        var deep = at.map { _ in dice.next() - 0.5 }
        let reach = 2 / Float(at.count).squareRoot()
        let crowd = neighbours(of: at, within: reach)
        // Tied books are not parted: the stronger the tie, the less.
        let tied = Dictionary(springs.map { (SIMD2(Int32(min($0.a, $0.b)), Int32(max($0.a, $0.b))), min($0.pull, 1)) }, uniquingKeysWith: max)
        for round in 0..<max(rounds, 1) {
            // Towards where its ties would have it, by a share that many ties cannot push past it.
            var (drawn, ties) = ([Float](repeating: 0, count: deep.count), [Float](repeating: 0, count: deep.count))
            for spring in springs where spring.a != spring.b {
                let force = (deep[spring.b] - deep[spring.a]) * spring.pull
                drawn[spring.a] += force
                drawn[spring.b] -= force
                ties[spring.a] += spring.pull
                ties[spring.b] += spring.pull
            }
            var move = deep.indices.map { depthSpring * drawn[$0] / (1 + depthSpring * ties[$0]) - deep[$0] * depthGravity }
            for (book, others) in crowd.enumerated() {
                for other in others {
                    let gap = deep[book] - deep[other.book]
                    guard abs(gap) < layer else { continue }
                    let up: Float = gap > 0 || (gap == 0 && book > other.book) ? 1 : -1
                    let free = 1 - (tied[SIMD2(Int32(min(book, other.book)), Int32(max(book, other.book)))] ?? 0)
                    move[book] += up * lift * free * other.close * (1 - abs(gap) / layer)
                }
            }
            let limit = 0.02 + 0.1 * (1 - Float(round) / Float(max(rounds, 1)))
            deep = zip(deep, move).map { $0 + min(max($1, -limit), limit) }
        }
        return levelled(deep)
    }

    /// For each book the books within `reach` of it on the flat sky, and how close each is, from 0 to 1.
    private static func neighbours(of at: [SIMD2<Float>], within reach: Float) -> [[(book: Int, close: Float)]] {
        func square(_ point: SIMD2<Float>) -> SIMD2<Int32> {
            SIMD2(Int32((point.x / reach).rounded(.down)), Int32((point.y / reach).rounded(.down)))
        }
        var squares: [SIMD2<Int32>: [Int]] = [:]
        for (book, point) in at.enumerated() { squares[square(point), default: []].append(book) }
        return at.enumerated().map { book, point in
            let own = square(point)
            return [Int32](-1...1).flatMap { dx in [Int32](-1...1).flatMap { dy in squares[own &+ SIMD2(dx, dy)] ?? [] } }
                .compactMap { other in
                    let distance = simd_distance(point, at[other])
                    return other != book && distance < reach ? (other, 1 - distance / reach) : nil
                }
        }
    }

    /// About their middle, with nearly all between -1 and 1 and none far beyond.
    private static func levelled(_ deep: [Float]) -> [Float] {
        let middle = deep.reduce(0, +) / Float(deep.count)
        let far = deep.map { abs($0 - middle) }.sorted()
        let reach = far[Int(Double(far.count - 1) * nearlyAll)]
        guard reach > 0 else { return deep.map { _ in 0 } }
        return deep.map { min(max(($0 - middle) / reach, -1.25), 1.25) }
    }

    /// Topics start on a sunflower, the largest in the middle, each book a little off its topic's seed.
    private static func start(count: Int, members: [[Int]], seed: UInt64) -> [SIMD2<Float>] {
        var dice = SkyDice(seed: seed)
        var at = [SIMD2<Float>](repeating: .zero, count: count)
        let spread = Float(count).squareRoot()
        let order = members.indices.sorted { (members[$1].count, $0) < (members[$0].count, $1) }
        for (rank, group) in order.enumerated() {
            let angle = Float(rank) * goldenAngle
            let centre = SIMD2(cos(angle), sin(angle)) * (spread * (Float(rank) / Float(members.count)).squareRoot())
            let width = Float(members[group].count).squareRoot() * 0.6 + 0.5
            for book in members[group] {
                let (turn, far) = (dice.next() * 2 * .pi, dice.next().squareRoot() * width)
                at[book] = centre + SIMD2(cos(turn), sin(turn)) * far
            }
        }
        return at
    }

    private static func pull(_ springs: [Spring], at: [SIMD2<Float>], by strength: Float, into move: inout [SIMD2<Float>]) {
        for spring in springs where spring.a != spring.b {
            let gap = at[spring.b] - at[spring.a]
            let force = gap * (strength * spring.pull * simd_length(gap))
            move[spring.a] += force
            move[spring.b] -= force
        }
    }

    /// Each book towards the middle of its topic, and the topics away from each other.
    private static func gather(_ members: [[Int]], at: [SIMD2<Float>], forces: Forces, into move: inout [SIMD2<Float>]) {
        let middles = members.map { books in
            books.isEmpty ? SIMD2<Float>.zero : books.reduce(SIMD2<Float>.zero) { $0 + at[$1] } / Float(books.count)
        }
        for (group, books) in members.enumerated() where !books.isEmpty {
            var away = SIMD2<Float>.zero
            for (other, others) in members.enumerated() where other != group && !others.isEmpty {
                let gap = middles[group] - middles[other]
                let distance = max(simd_length(gap), 1)
                away += gap * (forces.apart * Float(others.count).squareRoot() / (distance * distance * distance))
            }
            for book in books { move[book] += (middles[group] - at[book]) * forces.home + away }
        }
    }

    /// Books within reach of each other push apart. They are looked up by the square of the sky they
    /// stand in: comparing every book with every other is the square of the library, each round.
    private static func spread(_ at: [SIMD2<Float>], forces: Forces, into move: inout [SIMD2<Float>]) {
        func square(_ point: SIMD2<Float>) -> SIMD2<Int32> {
            SIMD2(Int32((point.x / forces.reach).rounded(.down)), Int32((point.y / forces.reach).rounded(.down)))
        }
        var squares: [SIMD2<Int32>: [Int]] = [:]
        for (book, point) in at.enumerated() { squares[square(point), default: []].append(book) }
        for (book, point) in at.enumerated() {
            let own = square(point)
            for dx in Int32(-1)...1 {
                for dy in Int32(-1)...1 {
                    for other in squares[own &+ SIMD2(dx, dy)] ?? [] where other != book {
                        let gap = point - at[other]
                        let distance = simd_length(gap)
                        guard distance < forces.reach else { continue }
                        // Two books on one spot part along a line of their own.
                        let line = distance > 1e-4 ? gap / distance
                            : SIMD2(cos(Float(book) * goldenAngle), sin(Float(book) * goldenAngle))
                        move[book] += line * (forces.push * (1 / max(distance, 0.05) - 1 / forces.reach))
                    }
                }
            }
        }
    }

    /// Nearly all the books stand within this much of the sky's radius; the few strays are drawn in.
    private static let body: Float = 0.9
    private static let nearlyAll = 0.98

    /// The same sky about its own middle, within a circle of radius 1. A few books far from the rest
    /// would shrink everything else to a dot, so they are brought in to the rim.
    private static func fitted(_ at: [SIMD2<Float>]) -> [SIMD2<Float>] {
        let middle = at.reduce(SIMD2<Float>.zero, +) / Float(at.count)
        let far = at.map { simd_distance($0, middle) }.sorted()
        let reach = far[Int(Double(far.count - 1) * nearlyAll)]
        guard reach > 0 else { return at.map { _ in .zero } }
        return at.map { point in
            let offset = (point - middle) / reach * body
            let length = simd_length(offset)
            guard length > body else { return offset }
            return offset / length * (body + (1 - body) * (1 - exp(-(length - body) / (1 - body))))
        }
    }
}

/// Numbers that look thrown but follow from their seed.
struct SkyDice: Sendable {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    /// From 0 up to 1.
    mutating func next() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(state >> 40) / Float(1 << 24)
    }
}
