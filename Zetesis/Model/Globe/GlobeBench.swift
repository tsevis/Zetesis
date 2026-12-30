import CoreGraphics

/// Where the photographed bench and the stand on it are laid in the view, so that they keep to the globe.
struct GlobeBench: Equatable {
    /// How large the picture is, for its size when the globe is seen whole.
    let scale: Double
    let height: Double
    /// The middle of the picture in the view.
    let middle: CGPoint
    /// From so near the stand is left out: it is under the view.
    let hasStand: Bool
    /// How high the view is when the picture is laid at its own size.
    private let unit: Double

    /// The picture's sides, for the height of the view when the globe is seen whole.
    static let wide = 2.5, tall = 1.25
    /// Nearer than this the wall would lose its grain.
    private static let nearest = 2.6
    /// The upper edge of the ring before the globe, in the same measure: how far under the middle it is at the front, and
    /// how it rises to its sides. Read off the picture (GlobeStand).
    private static let ring = 0.306, rise = 0.375

    init(_ camera: GlobeCamera, in size: CGSize) {
        let closeness = camera.closeness
        scale = min(closeness, Self.nearest)
        hasStand = closeness < Self.nearest
        unit = size.height * scale
        height = unit * Self.tall
        // Never so low that the picture ends inside the view.
        let low = min(max(camera.middle(in: size).y - size.height / 2, 0), (height - size.height) / 2)
        middle = CGPoint(x: size.width / 2, y: size.height / 2 + low)
    }

    var width: Double { unit * Self.wide }

    /// Whether the ring stands before a point of the globe.
    func covers(_ point: CGPoint) -> Bool {
        guard hasStand, unit > 0 else { return false }
        let (across, down) = ((point.x - middle.x) / unit, (point.y - middle.y) / unit)
        return down > Self.ring - Self.rise * across * across
    }
}
