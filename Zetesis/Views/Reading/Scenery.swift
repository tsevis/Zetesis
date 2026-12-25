import SwiftUI

/// The places of the reading room, painted in broad shapes: they are only ever seen out of focus.
/// Every measure is a share of the room, so a place looks the same at any size.
enum Scenery {
    static func draw(_ scene: RoomScene, in context: inout GraphicsContext, size: CGSize) {
        let brush = Brush(context: context, size: size)
        switch scene {
        case .beach: beach(brush)
        case .room: room(brush)
        case .evening: evening(brush)
        case .garden: garden(brush)
        default: brush.band(0, 1, [Color(hex: 0xDCD7CD), Color(hex: 0xBDB7AB)])
        }
    }

    private static func beach(_ brush: Brush) {
        brush.band(0, 0.5, [Color(hex: 0x7DB9E8), Color(hex: 0xDDEEF6)])
        brush.glow(0.74, 0.16, 0.2, Color(hex: 0xFFF6D8))
        brush.blob(-0.05, 0.43, 0.36, 0.09, Color(hex: 0x5E7F78))
        brush.band(0.5, 0.66, [Color(hex: 0x2B86AC), Color(hex: 0x63C6CB)])
        brush.band(0.655, 0.68, [.white, Color(hex: 0xF3EAD3)])
        brush.band(0.68, 1, [Color(hex: 0xEBDAB5), Color(hex: 0xD6BA88)])
        brush.box(0.215, 0.5, 0.012, 0.3, Color(hex: 0x8A6B4A))
        brush.blob(0.1, 0.44, 0.24, 0.12, Color(hex: 0xE2553D))
        brush.box(0.1, 0.84, 0.2, 0.05, Color(hex: 0x2F9E9A))
        brush.box(0.62, 0.86, 0.16, 0.045, Color(hex: 0xF2C14E))
    }

    private static func room(_ brush: Brush) {
        brush.band(0, 0.74, [Color(hex: 0xECE2D2), Color(hex: 0xDDD0BC)])
        brush.band(0.74, 1, [Color(hex: 0xB78858), Color(hex: 0x946A41)])
        brush.box(0.58, 0.08, 0.3, 0.54, .white)
        brush.box(0.595, 0.1, 0.27, 0.5, Color(hex: 0xCFE7F7))
        brush.glow(0.73, 0.3, 0.22, .white)
        brush.box(0.9, 0.05, 0.08, 0.64, Color(hex: 0xC8B79E))
        brush.blob(0.42, 0.78, 0.4, 0.16, Color(hex: 0xE9CFA0).opacity(0.7))
        brush.box(0.22, 0.14, 0.15, 0.22, Color(hex: 0x3B4A5C))
        brush.box(0.245, 0.17, 0.1, 0.16, Color(hex: 0xD98E5A))
        brush.box(0.2, 0.56, 0.22, 0.25, Color(hex: 0xC7973A))
        brush.box(0.065, 0.62, 0.07, 0.15, Color(hex: 0xB4623F))
        for leaf in [(0.02, 0.36), (0.09, 0.3), (0.13, 0.42), (0.05, 0.47)] {
            brush.blob(leaf.0, leaf.1, 0.1, 0.17, Color(hex: 0x2F6B45))
        }
    }

    private static func evening(_ brush: Brush) {
        brush.band(0, 0.78, [Color(hex: 0x1B1924), Color(hex: 0x2B2019)])
        brush.band(0.78, 1, [Color(hex: 0x2A1D14), Color(hex: 0x17110D)])
        brush.box(0.4, 0.08, 0.19, 0.46, Color(hex: 0x10182B))
        var dice = Dice(seed: 7)
        let lights = [Color(hex: 0xFFD27A), Color(hex: 0xFF9E5E), Color(hex: 0x9CC4FF), Color(hex: 0xFFF1C9)]
        for _ in 0..<26 {
            brush.dot(0.41 + dice.next() * 0.17, 0.1 + dice.next() * 0.42, 0.006 + dice.next() * 0.01,
                      lights[Int(dice.next() * 4) % 4].opacity(0.9))
        }
        let spines = [Color(hex: 0x6B2E26), Color(hex: 0x2E4A44), Color(hex: 0x8A6A2C), Color(hex: 0x33334F), Color(hex: 0x5A3B24)]
        for shelf in 0..<3 {
            var x = 0.65
            while x < 0.97 {
                let width = 0.012 + dice.next() * 0.02
                brush.box(x, 0.1 + Double(shelf) * 0.22, width, 0.17, spines[Int(dice.next() * 5) % 5])
                x += width + 0.003
            }
        }
        brush.glow(0.2, 0.34, 0.42, Color(hex: 0xFFB05A).opacity(0.75))
        brush.blob(0.14, 0.26, 0.12, 0.1, Color(hex: 0xFFE2AE))
        brush.box(0.195, 0.36, 0.01, 0.42, Color(hex: 0x3A2A1C))
    }

    private static func garden(_ brush: Brush) {
        brush.band(0, 1, [Color(hex: 0xDDEFB2), Color(hex: 0x6FA65B), Color(hex: 0x2C653A)])
        brush.glow(0.8, 0.12, 0.34, Color(hex: 0xFFF7C2).opacity(0.9))
        brush.box(0.07, 0, 0.05, 1, Color(hex: 0x4B3A2A))
        var dice = Dice(seed: 3)
        let leaves = [Color(hex: 0xBFE27A), Color(hex: 0x3F8A4E), Color(hex: 0xF1F3A6), Color(hex: 0x1F5A35)]
        for _ in 0..<46 {
            brush.dot(dice.next(), dice.next(), 0.02 + dice.next() * 0.05, leaves[Int(dice.next() * 4) % 4].opacity(0.45))
        }
        let flowers = [Color(hex: 0xF4A6C0), .white, Color(hex: 0xF6B04A), Color(hex: 0xC98BE0)]
        for _ in 0..<18 {
            brush.dot(dice.next(), 0.55 + dice.next() * 0.42, 0.01 + dice.next() * 0.014, flowers[Int(dice.next() * 4) % 4])
        }
    }
}

/// Paints in shares of the room: 0 is the left or the top, 1 the right or the bottom.
private struct Brush {
    let context: GraphicsContext
    let size: CGSize

    private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(x: x * size.width, y: y * size.height, width: width * size.width, height: height * size.height)
    }

    /// A band across the room, from one height to another, shaded downwards.
    func band(_ top: Double, _ bottom: Double, _ colours: [Color]) {
        let rect = rect(0, top, 1, bottom - top)
        context.fill(Path(rect), with: .linearGradient(Gradient(colors: colours),
                                                       startPoint: CGPoint(x: rect.midX, y: rect.minY),
                                                       endPoint: CGPoint(x: rect.midX, y: rect.maxY)))
    }

    func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ colour: Color) {
        context.fill(Path(rect(x, y, width, height)), with: .color(colour))
    }

    func blob(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ colour: Color) {
        context.fill(Path(ellipseIn: rect(x, y, width, height)), with: .color(colour))
    }

    /// A round light; its radius is a share of the room's width.
    func dot(_ x: Double, _ y: Double, _ radius: Double, _ colour: Color) {
        let r = radius * size.width, centre = CGPoint(x: x * size.width, y: y * size.height)
        context.fill(Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r)), with: .color(colour))
    }

    /// Light that fades away from a point.
    func glow(_ x: Double, _ y: Double, _ radius: Double, _ colour: Color) {
        let r = radius * size.width, centre = CGPoint(x: x * size.width, y: y * size.height)
        context.fill(Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r)),
                     with: .radialGradient(Gradient(colors: [colour, colour.opacity(0)]), center: centre, startRadius: 0, endRadius: r))
    }
}

/// The same numbers at every drawing, so that a place does not shimmer when the window changes size.
private struct Dice {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    /// From 0 up to 1.
    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 40) / Double(1 << 24)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
