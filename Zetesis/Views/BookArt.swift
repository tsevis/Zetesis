import SwiftUI

extension RGB {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
}

/// The colours of the shelves, for light and dark windows.
struct ShelfLook {
    let wall: [Color]
    let ledge, lip, ink: Color

    init(_ scheme: ColorScheme) { self = scheme == .dark ? Self.dark : Self.light }

    private init(wall: [RGB], ledge: RGB, lip: RGB, ink: RGB) {
        (self.wall, self.ledge, self.lip, self.ink) = (wall.map(\.color), ledge.color, lip.color, ink.color)
    }

    private static let light = ShelfLook(
        wall: [RGB(r: 0.955, g: 0.95, b: 0.94), RGB(r: 0.905, g: 0.898, b: 0.885)], ledge: RGB(r: 0.945, g: 0.875, b: 0.775),
        lip: RGB(r: 0.855, g: 0.755, b: 0.625), ink: RGB(r: 0.17, g: 0.15, b: 0.13))
    private static let dark = ShelfLook(
        wall: [RGB(r: 0.185, g: 0.18, b: 0.175), RGB(r: 0.115, g: 0.112, b: 0.11)], ledge: RGB(r: 0.64, g: 0.55, b: 0.44),
        lip: RGB(r: 0.45, g: 0.375, b: 0.29), ink: RGB(r: 0.93, g: 0.91, b: 0.88))
}

/// Draws one book into a shelf's canvas.
struct BookArt {
    let id: Int64
    /// Written on the spine, and stamped on a cover that does not say it; empty for a scan's code.
    let title: String
    let traits: CoverTraits
    let picture: CGImage?

    private static let faces = ["AvenirNextCondensed-DemiBold", "Didot-Bold", "HelveticaNeue-CondensedBold",
                                "Baskerville-SemiBold", "Futura-Medium", "AvenirNext-Medium"]
    private static let stampFace = "Didot-Bold"
    private static let gilt = Color(.sRGB, red: 0.90, green: 0.79, blue: 0.55)
    /// Spines narrower than this, in points, stay without a title: it could not be read.
    private static let narrowestTitled = 8.5
    private static let widestPlain = 17.0
    private static let letterSizes = 6.5...17.0
    /// Long titles on thick books are set smaller, but not below this, before they are cut short.
    private static let smallestShrunk = 9.0

    init(book: Book, traits: CoverTraits, picture: CGImage?) {
        id = book.id
        title = traits.label ?? (ShelfLabel.isCode(book.title) ? "" : ShelfLabel.short(book.title))
        self.traits = traits
        self.picture = picture
    }

    // MARK: - Cover

    func drawTile(_ context: GraphicsContext, in rect: CGRect) {
        context.fill(Path(rect), with: .color(traits.mean.color))
        if let picture { context.draw(Image(decorative: picture, scale: 1), in: rect) }
    }

    func drawCover(_ context: GraphicsContext, in rect: CGRect) {
        var shadowed = context
        shadowed.addFilter(.shadow(color: .black.opacity(0.36), radius: 5, x: 0, y: 2.5))
        shadowed.fill(Path(rect), with: .color(traits.mean.color))
        if let picture { context.draw(Image(decorative: picture, scale: 1), in: rect) }
        if traits.kind != .cover { stamp(context, in: rect) }
        // The groove where the cover folds.
        let groove = CGRect(x: rect.minX, y: rect.minY, width: rect.width * 0.05, height: rect.height)
        context.fill(Path(groove), with: .linearGradient(
            Gradient(colors: [.white.opacity(0.18), .black.opacity(0.20), .clear]),
            startPoint: groove.origin, endPoint: CGPoint(x: groove.maxX, y: groove.minY)))
    }

    private func stamp(_ context: GraphicsContext, in rect: CGRect) {
        let ink = traits.mean.luminance > 0.55 ? Color.black.opacity(0.72) : Self.gilt
        let inset = rect.width * 0.06
        context.stroke(Path(rect.insetBy(dx: inset, dy: inset)), with: .color(ink.opacity(0.55)), lineWidth: 0.6)
        guard !title.isEmpty else { return }
        let text = context.resolve(Text(title).font(font(Self.stampFace, size: max(7, rect.width * 0.105))).foregroundStyle(ink))
        context.draw(text, in: CGRect(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.16,
                                      width: rect.width * 0.76, height: rect.height * 0.55))
    }

    // MARK: - Spine

    func drawSpine(_ context: GraphicsContext, in rect: CGRect) {
        var clipped = context
        clipped.clip(to: Path(roundedRect: rect, cornerRadius: min(1.5, rect.width / 3)))
        clipped.fill(Path(rect), with: .color(traits.spine.color))
        if let picture, traits.kind == .cover, traits.spine.luminance < 0.82 {
            drawWrap(clipped, picture, in: rect)
        }
        let ink = traits.spine.luminance > 0.5 ? Color.black.opacity(0.82) : Color.white.opacity(0.93)
        if rect.width >= Self.narrowestTitled, !title.isEmpty { letter(clipped, ink, in: rect) }
        if rect.width > Self.widestPlain {
            for y in [rect.minY + 4, rect.maxY - 5] {
                clipped.fill(Path(CGRect(x: rect.minX, y: y, width: rect.width, height: 0.8)), with: .color(ink.opacity(0.45)))
            }
        }
        clipped.fill(Path(rect), with: .linearGradient(
            Gradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .white.opacity(0.16), location: 0.28),
                             .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.36), location: 1)]),
            startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
    }

    /// The cover's left edge, faintly, as if its picture went on round the spine.
    private func drawWrap(_ context: GraphicsContext, _ picture: CGImage, in rect: CGRect) {
        let edge = CGRect(x: 0, y: 0, width: max(2, picture.width / 22), height: picture.height)
        guard let strip = picture.cropping(to: edge) else { return }
        var faint = context
        faint.opacity = 0.4
        faint.draw(Image(decorative: strip, scale: 1), in: rect)
    }

    private func letter(_ context: GraphicsContext, _ ink: Color, in rect: CGRect) {
        let face = Self.faces[Int(id.magnitude % UInt64(Self.faces.count))], room = rect.height - 20
        func set(_ size: Double) -> (text: GraphicsContext.ResolvedText, size: CGSize) {
            let text = context.resolve(Text(title).font(font(face, size: size)).foregroundStyle(ink))
            return (text, text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity)))
        }
        let size = min(max(rect.width * 0.56, Self.letterSizes.lowerBound), Self.letterSizes.upperBound)
        var (text, measured) = set(size)
        if measured.width > room, size > Self.smallestShrunk {
            (text, measured) = set(max(size * room / measured.width * 0.98, Self.smallestShrunk))
        }
        var turned = context
        turned.translateBy(x: rect.midX, y: rect.minY + 9)
        turned.rotate(by: .degrees(90))
        // One line high, so a title too long for the spine ends in "…".
        turned.draw(text, in: CGRect(x: 0, y: -measured.height / 2, width: room, height: measured.height))
    }

    /// The Latin faces have no Greek, Cyrillic or Chinese letters to match; those titles get the system's serif.
    private func font(_ face: String, size: CGFloat) -> Font {
        let isLatin = title.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x2000..<0x2070).contains($0.value) }
        return isLatin ? .custom(face, fixedSize: size) : .system(size: size, weight: .semibold, design: .serif)
    }
}
