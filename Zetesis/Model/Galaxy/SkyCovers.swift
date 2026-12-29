import CoreGraphics
import simd

/// The books' covers, which take the place of the stars as the sky comes near.
enum SkyCovers {
    /// The height of a cover, in points, at which covers begin to show, and at which the stars are gone.
    static let first: CGFloat = 20
    static let whole: CGFloat = 36
    static let tallest: CGFloat = 280
    /// Taller than this, a cover needs its large picture.
    static let fine: CGFloat = 64
    /// The width of a cover to its height, for a book with no picture.
    static let shape: CGFloat = 0.7
    /// The most large pictures read for one view; the books farther from its middle keep their small ones.
    static let mostFine = 400
    /// The height of a cover to the room each book would have, were the books spread evenly.
    private static let room: Float = 0.6
    private static let fewBooks = 16

    /// How tall a cover in the middle of the view is drawn.
    static func height(for camera: SkyCamera, in size: CGSize, among count: Int) -> CGFloat {
        min(CGFloat(camera.unit(in: size) * room / Float(max(count, fewBooks)).squareRoot()), tallest)
    }

    /// From 0, only stars, to 1, only covers.
    static func showing(_ height: CGFloat) -> Double { Double(min(max((height - first) / (whole - first), 0), 1)) }

    /// The stars whose covers the view needs, those nearest its middle first; none while only stars show.
    static func wanted(in sky: Sky, camera: SkyCamera, size: CGSize) -> [Int] {
        let height = height(for: camera, in: size, among: sky.stars.count)
        guard showing(height) > 0 else { return [] }
        let view = CGRect(origin: .zero, size: size).insetBy(dx: -height, dy: -height)
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let seen = sky.stars.enumerated().compactMap { n, star -> (star: Int, far: CGFloat)? in
            let point = camera.place(star.at, depth: star.deep, in: size).point
            return view.contains(point) ? (n, hypot(point.x - middle.x, point.y - middle.y)) : nil
        }
        return seen.sorted { ($0.far, $0.star) < ($1.far, $1.star) }.map(\.star)
    }
}
