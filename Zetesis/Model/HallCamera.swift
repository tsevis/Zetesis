import CoreGraphics

/// Where one stands before the wall of the library: what is in the middle of the view, and how near.
struct HallCamera: Equatable, Sendable {
    var middle = CGPoint.zero
    /// Points of the view to a centimetre of the wall.
    var scale = 1.0

    static let scales = 0.16...7.0
    /// Round what is framed, in points of the view.
    private static let margin = 26.0

    func seen(_ place: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: (place.x - middle.x) * scale + size.width / 2, y: (place.y - middle.y) * scale + size.height / 2)
    }

    func seen(_ frame: CGRect, in size: CGSize) -> CGRect {
        CGRect(origin: seen(frame.origin, in: size), size: CGSize(width: frame.width * scale, height: frame.height * scale))
    }

    func place(under point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: (point.x - size.width / 2) / scale + middle.x, y: (point.y - size.height / 2) / scale + middle.y)
    }

    func moved(by offset: CGSize) -> HallCamera {
        HallCamera(middle: CGPoint(x: middle.x - offset.width / scale, y: middle.y - offset.height / scale), scale: scale)
    }

    /// Part of the way to a place: 0 for none of it, 1 to have it in the middle.
    func turned(to place: CGPoint, by part: Double) -> HallCamera {
        HallCamera(middle: CGPoint(x: middle.x + (place.x - middle.x) * part, y: middle.y + (place.y - middle.y) * part), scale: scale)
    }

    /// Nearer or farther; what is under the point stays under it.
    func zoomed(by factor: Double, about point: CGPoint, in size: CGSize) -> HallCamera {
        let now = Self.within(scale * factor), place = place(under: point, in: size)
        return HallCamera(middle: CGPoint(x: place.x - (point.x - size.width / 2) / now, y: place.y - (point.y - size.height / 2) / now), scale: now)
    }

    /// The camera that shows all of a part of the wall.
    static func framing(_ frame: CGRect, in size: CGSize) -> HallCamera {
        let fitting = min((size.width - 2 * margin) / max(frame.width, 1), (size.height - 2 * margin) / max(frame.height, 1))
        return HallCamera(middle: CGPoint(x: frame.midX, y: frame.midY), scale: within(fitting))
    }

    private static func within(_ scale: Double) -> Double { min(max(scale, scales.lowerBound), scales.upperBound) }
}
