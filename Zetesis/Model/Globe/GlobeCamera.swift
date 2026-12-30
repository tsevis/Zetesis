import CoreGraphics
import Foundation
import simd

/// A place on the globe, in radians. The globe is one unit from its middle to the sea.
struct GlobePlace: Equatable, Hashable, Sendable {
    var latitude: Double, longitude: Double

    init(latitude: Double, longitude: Double) { (self.latitude, self.longitude) = (latitude, longitude) }

    init(degrees longitude: Double, _ latitude: Double) {
        self.init(latitude: latitude * .pi / 180, longitude: longitude * .pi / 180)
    }

    /// The place under a point, whichever its distance from the middle.
    init(under point: SIMD3<Double>) {
        let up = simd_normalize(point)
        self.init(latitude: asin(min(max(up.y, -1), 1)), longitude: atan2(up.x, up.z))
    }

    /// Straight up from here, to the east and to the north.
    var up: SIMD3<Double> { SIMD3(cos(latitude) * sin(longitude), sin(latitude), cos(latitude) * cos(longitude)) }
    var east: SIMD3<Double> { SIMD3(cos(longitude), 0, -sin(longitude)) }
    var north: SIMD3<Double> { simd_cross(up, east) }
}

/// Where the globe is looked at from. From afar it is seen whole; nearer, the eye comes down beside what it looks at, so
/// that the piles of books are seen from their side and not from above.
struct GlobeCamera: Equatable, Sendable {
    /// The place in the middle of the view.
    var place = GlobePlace(degrees: -28, 40)
    /// 0 is the whole globe, 1 a few piles.
    var near = 0.0

    /// From the top of the view to its foot, in radians.
    static let opening = 30 * Double.pi / 180
    private static let farthest = 5.2, nearest = 0.36
    private static let steepest = 58 * Double.pi / 180
    private static let highest = 78 * Double.pi / 180

    private static func smooth(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// From the eye to what it looks at.
    private var reach: Double { Self.farthest * pow(Self.nearest / Self.farthest, near) }
    /// How far from the middle of the globe towards its surface the eye looks.
    private var depth: Double { Self.smooth(near / 0.6) }
    private var target: SIMD3<Double> { place.up * depth }

    var eye: SIMD3<Double> {
        let lean = Self.steepest * Self.smooth((near - 0.15) / 0.85)
        return target + reach * (cos(lean) * place.up - sin(lean) * place.north)
    }

    /// The eye's own axes: to its right, upwards, and backwards.
    var axes: (right: SIMD3<Double>, up: SIMD3<Double>, back: SIMD3<Double>) {
        let back = simd_normalize(eye - target), right = simd_normalize(simd_cross(place.north, back))
        return (right, simd_cross(back, right), back)
    }

    /// How large the globe is seen, for its size when it is seen whole.
    var closeness: Double {
        func size(_ away: Double) -> Double { 1 / (away * away - 1).squareRoot() }
        return size(simd_length(eye)) / size(Self.farthest)
    }

    /// How many points of the view one unit has, so far from the eye.
    func scale(at away: Double, in size: CGSize) -> Double { size.height / 2 / tan(Self.opening / 2) / max(away, 0.01) }

    /// Where the middle of the globe is in the view.
    func middle(in size: CGSize) -> CGPoint {
        let (right, up, back) = axes, eye = eye, unit = scale(at: simd_dot(eye, back), in: size)
        return CGPoint(x: size.width / 2 - simd_dot(eye, right) * unit, y: size.height / 2 + simd_dot(eye, up) * unit)
    }

    /// Where a point is seen, or nil when it is behind the globe or the eye.
    func seen(_ point: SIMD3<Double>, in size: CGSize) -> CGPoint? {
        let (right, up, back) = axes, eye = eye, offset = point - eye, ahead = -simd_dot(offset, back)
        guard ahead > 0.01, size.height > 0, !Self.isHidden(point, from: eye) else { return nil }
        let unit = scale(at: ahead, in: size)
        return CGPoint(x: size.width / 2 + simd_dot(offset, right) * unit, y: size.height / 2 - simd_dot(offset, up) * unit)
    }

    /// The place of the globe that is seen at a point of the view.
    func place(at point: CGPoint, in size: CGSize) -> GlobePlace? {
        let ray = ray(at: point, in: size)
        return ground(along: ray).map { GlobePlace(under: eye + ray * $0) }
    }

    /// The way the eye looks at a point of the view.
    func ray(at point: CGPoint, in size: CGSize) -> SIMD3<Double> {
        let (right, up, back) = axes, unit = tan(Self.opening / 2) / (max(size.height, 1) / 2)
        return simd_normalize(right * (point.x - size.width / 2) * unit - up * (point.y - size.height / 2) * unit - back)
    }

    /// How far from the eye the globe is along a ray.
    func ground(along ray: SIMD3<Double>) -> Double? { Self.meeting(from: eye, along: ray) }

    /// Looks at a place from where a stretch of the globe this broad, in radians, fills the view.
    static func over(_ place: GlobePlace, breadth: Double) -> GlobeCamera {
        let reach = max(breadth, 0.01) / (2 * tan(opening / 2))
        return GlobeCamera(place: place, near: min(max(log(farthest / reach) / log(farthest / nearest), 0), 0.9))
    }

    /// How far along a ray the globe is.
    private static func meeting(from eye: SIMD3<Double>, along ray: SIMD3<Double>) -> Double? {
        let along = simd_dot(eye, ray), left = along * along - simd_length_squared(eye) + 1
        guard left >= 0, case let far = -along - left.squareRoot(), far > 0 else { return nil }
        return far
    }

    private static func isHidden(_ point: SIMD3<Double>, from eye: SIMD3<Double>) -> Bool {
        let way = point - eye, length = simd_length(way)
        return meeting(from: eye, along: way / length).map { $0 < length - 0.002 } ?? false
    }

    /// The globe turned by a drag: what was under the pointer stays about there.
    func turned(by offset: CGSize, in size: CGSize) -> GlobeCamera {
        guard size.height > 0 else { return self }
        let unit = 2 * tan(Self.opening / 2) * (reach + depth - 1) / size.height
        var next = self
        next.place.latitude = min(max(place.latitude + offset.height * unit, -Self.highest), Self.highest)
        next.place.longitude = (place.longitude - offset.width * unit / max(cos(place.latitude), 0.35)).remainder(dividingBy: 2 * .pi)
        return next
    }

    func zoomed(by factor: Double) -> GlobeCamera {
        var next = self
        next.near = min(max(near + log(factor) / log(Self.farthest / Self.nearest), 0), 1)
        return next
    }

    /// The same view, from as much farther as it takes for a point over the globe to be seen inside `room`. The globe turns
    /// to the point where that keeps it nearer.
    func keeping(_ point: SIMD3<Double>, inside room: CGRect, of size: CGSize) -> GlobeCamera {
        let there = GlobePlace(under: point)
        for near in stride(from: near, to: 0, by: -0.02) {
            for place in [place, there] {
                let camera = GlobeCamera(place: place, near: near)
                if let seen = camera.seen(point, in: size), room.contains(seen) { return camera }
            }
        }
        return GlobeCamera(place: there)
    }

    /// Part of the way to another place, by the shorter side of the globe. A long way goes over a height.
    func going(to end: GlobeCamera, done: Double) -> GlobeCamera {
        let eased = Self.smooth(done), turn = (end.place.longitude - place.longitude).remainder(dividingBy: 2 * .pi)
        let way = acos(min(max(simd_dot(place.up, end.place.up), -1), 1))
        var next = self
        next.place = GlobePlace(latitude: place.latitude + (end.place.latitude - place.latitude) * eased,
                                longitude: (place.longitude + turn * eased).remainder(dividingBy: 2 * .pi))
        let rise = min(way / .pi, 1) * min(near, end.near) * sin(.pi * eased)
        next.near = near + (end.near - near) * eased - rise
        return next
    }
}
