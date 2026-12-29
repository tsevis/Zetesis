import SwiftUI

/// The cart's photographs, made in Blender piece by piece (Scripts/art/spaces/cart.py). Each lies in a frame
/// around its own zero, in points; the books stand at zero height, and `up` counts from there.
enum CartPicture: String {
    case deck = "CartDeck", end = "CartEnd", band = "CartBand", wheel = "CartWheel", handle = "CartHandle", grip = "CartGrip"

    /// How far right and up a thing is seen for every point it stands farther back.
    static let depth = (right: 0.28, up: 0.34)
    /// The front and the back of the platform, from where the books stand.
    static let front = -26.0, back = 54.0
    /// The longest platform there is a picture of.
    static let longest = 1700.0
    /// The closed end is one picture with this much of the platform.
    static let join = 34.0
    /// What a handle's pictures go from and to, a degree apart.
    static let degrees = -4...16
    /// What a dark window leaves of the brass and the wood.
    static let dusk = Color(.sRGB, red: 0.74, green: 0.66, blue: 0.58)

    /// The frame of one picture: its left, its top and its size.
    private var frame: (left: Double, up: Double, size: CGSize) {
        switch self {
        case .deck: (-14, 56, CGSize(width: 14 + Self.longest, height: 80))
        case .end: (-50, 84, CGSize(width: 90, height: 110))
        case .band: (-14, 24, CGSize(width: 36, height: 48))
        case .wheel: (-20, 0, CGSize(width: 40, height: 46))
        case .handle, .grip: (-12, 120, CGSize(width: 90, height: 84))
        }
    }

    var size: CGSize { frame.size }

    /// Pictures side by side on one sheet.
    private var count: Int {
        switch self {
        case .wheel: CartWheel.turns
        case .handle, .grip: Self.degrees.count
        case .deck, .end, .band: 1
        }
    }

    /// Where the picture lies when its zero is at this point.
    func place(at zero: CGPoint) -> CGRect {
        CGRect(origin: CGPoint(x: zero.x + frame.left, y: zero.y - frame.up), size: frame.size)
    }

    @MainActor func draw(_ index: Int = 0, in context: GraphicsContext, at zero: CGPoint) {
        draw(index, in: context, over: place(at: zero))
    }

    @MainActor func draw(_ index: Int, in context: GraphicsContext, over rect: CGRect) {
        let sheet = context.resolve(Image(nsImage: Stage.photograph(rawValue, "png")).interpolation(.high))
        var context = context
        if count > 1 { context.clip(to: Path(rect)) }
        context.draw(sheet, in: CGRect(x: rect.minX - Double(index) * rect.width, y: rect.minY,
                                       width: rect.width * Double(count), height: rect.height))
    }
}
