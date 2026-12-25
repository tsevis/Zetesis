import CoreGraphics
import simd

/// Where the sky is looked at from: what is in the middle of the view, and from how near.
struct SkyCamera: Equatable, Sendable {
    /// The point of the sky in the middle of the view.
    var centre: SIMD2<Float> = .zero
    /// 1 shows the whole sky.
    var zoom: Float = 1

    /// How far the sky leans back: 0 looks straight down on it, and it is flat.
    var tilt: Float = 0
    /// The sky turned about the point in the middle of the view.
    var turn: Float = 0

    /// A point of the sky as the view shows it.
    struct Seen: Equatable, Sendable {
        let point: CGPoint
        /// How large things there are drawn: more than 1 on the near side of a leaning sky.
        let scale: CGFloat
        /// How near the eye it is; what is nearer is drawn over what is farther.
        let near: Float
    }

    static let nearest: Float = 60
    static let steepest: Float = 1.25
    /// How the sky leans when it is first shown deep.
    static let leaning: Float = 0.95
    /// From the middle of the sky's thickness to its top, in units of its radius.
    static let deep: Float = 0.42
    /// How much larger the nearest things are drawn than those in the middle, at most.
    private static let larger: Float = 0.45
    /// Leaning and turning for a drag of one point.
    private static let orbit: Float = 0.006
    /// How much of the view's smaller side the whole sky takes.
    private static let filled: Float = 0.94

    /// Points of the view to one unit of the sky.
    func unit(in size: CGSize) -> Float { max(Float(min(size.width, size.height)) / 2 * Self.filled * zoom, 1) }

    func point(_ at: SIMD2<Float>, in size: CGSize) -> CGPoint {
        let offset = (at - centre) * unit(in: size)
        return CGPoint(x: size.width / 2 + CGFloat(offset.x), y: size.height / 2 + CGFloat(offset.y))
    }

    /// Where a point of the sky that stands `depth` above or below its middle is seen. The eye is far:
    /// what is near is drawn larger, but stays where it is, so a book does not slide as it comes near.
    func place(_ at: SIMD2<Float>, depth: Float, in size: CGSize) -> Seen {
        let flat = turned(at - centre, by: turn), high = depth * Self.deep
        let (lean, level) = (sin(tilt), cos(tilt))
        let offset = SIMD2(flat.x, flat.y * level - high * lean) * unit(in: size)
        let near = flat.y * lean + high * level
        return Seen(point: CGPoint(x: size.width / 2 + CGFloat(offset.x), y: size.height / 2 + CGFloat(offset.y)),
                    scale: CGFloat(1 + Self.larger * lean * min(max(near, -1), 1)), near: near)
    }

    /// The point in the middle of the sky's thickness that is seen at `point`.
    func sky(_ point: CGPoint, in size: CGSize) -> SIMD2<Float> { centre + flat(Self.fromMiddle(point, in: size), in: size) }

    /// The sky leant and turned by a drag of `offset` points: down looks more from above.
    func orbited(by offset: CGSize) -> SkyCamera {
        var next = self
        next.tilt = min(max(tilt - Float(offset.height) * Self.orbit, 0), Self.steepest)
        next.turn = turn - Float(offset.width) * Self.orbit
        return next
    }

    func turned(by angle: Float) -> SkyCamera {
        var next = self
        next.turn = turn + angle
        return next
    }

    /// Nearer or farther, with what is under `point` staying under it.
    func zoomed(by factor: Float, about point: CGPoint, in size: CGSize) -> SkyCamera {
        let under = sky(point, in: size)
        var next = self
        next.zoom = min(max(zoom * factor, 1), Self.nearest)
        next.centre = under - next.flat(Self.fromMiddle(point, in: size), in: size)
        return next.held()
    }

    /// The sky dragged by `offset` points of the view.
    func moved(by offset: CGSize, in size: CGSize) -> SkyCamera {
        var next = self
        next.centre -= flat(SIMD2(Float(offset.width), Float(offset.height)), in: size)
        return next.held()
    }

    /// The camera that shows all of `points` as large as the view allows, with some room round them.
    static func framing(_ points: [SIMD2<Float>], in size: CGSize, room: Float = 0.88) -> SkyCamera {
        guard let first = points.first, size.width > 0, size.height > 0 else { return SkyCamera() }
        let (low, high) = points.reduce((first, first)) { (simd_min($0.0, $1), simd_max($0.1, $1)) }
        let span = simd_max(high - low, SIMD2(repeating: 1e-3)) * SkyCamera().unit(in: size)
        let zoom = min(Float(size.width) * room / span.x, Float(size.height) * room / span.y)
        return SkyCamera(centre: (low + high) / 2, zoom: min(max(zoom, 1), nearest)).held()
    }

    private static func fromMiddle(_ point: CGPoint, in size: CGSize) -> SIMD2<Float> {
        SIMD2(Float(point.x - size.width / 2), Float(point.y - size.height / 2))
    }

    /// An offset in points of the view as one in the sky, undoing the lean and the turn.
    private func flat(_ offset: SIMD2<Float>, in size: CGSize) -> SIMD2<Float> {
        turned(SIMD2(offset.x, offset.y / cos(tilt)) / unit(in: size), by: -turn)
    }

    private func turned(_ offset: SIMD2<Float>, by angle: Float) -> SIMD2<Float> {
        let (s, c) = (sin(angle), cos(angle))
        return SIMD2(offset.x * c - offset.y * s, offset.x * s + offset.y * c)
    }

    /// The middle of the view stays within the sky.
    private func held() -> SkyCamera {
        let far = simd_length(centre)
        guard far > 1 else { return self }
        var next = self
        next.centre = centre / far
        return next
    }
}
