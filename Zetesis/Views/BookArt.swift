import SwiftUI

extension RGB {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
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
    /// A word of fewer letters fits on any cover.
    private static let shortWord = 9
    private static let stampFace = "Didot-Bold"
    private static let foil = Color(.sRGB, red: 0.90, green: 0.90, blue: 0.89)
    /// Spines narrower than this, in points, stay without a title: it could not be read.
    private static let narrowestTitled = 8.5
    private static let widestPlain = 17.0
    private static let letterSizes = 6.5...17.0
    /// Long titles on thick books are set smaller, but not below this, before they are cut short.
    private static let smallestShrunk = 9.0

    init(book: Book, traits: CoverTraits, picture: CGImage?) {
        id = book.id
        title = traits.label ?? ShelfLabel.onSpine(book.title)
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
        drawFlat(context, in: rect)
    }

    /// The cover without its shade on what is behind it.
    func drawFlat(_ context: GraphicsContext, in rect: CGRect) {
        context.fill(Path(rect), with: .color(traits.mean.color))
        if let picture { context.draw(Image(decorative: picture, scale: 1), in: rect) }
        if traits.kind != .cover { stamp(context, in: rect) }
        // The groove where the cover folds.
        let groove = CGRect(x: rect.minX, y: rect.minY, width: rect.width * 0.05, height: rect.height)
        context.fill(Path(groove), with: .linearGradient(
            Gradient(colors: [.white.opacity(0.18), .black.opacity(0.20), .clear]),
            startPoint: groove.origin, endPoint: CGPoint(x: groove.maxX, y: groove.minY)))
    }

    private func stamp(_ context: GraphicsContext, in rect: CGRect) {
        let ink = traits.mean.luminance > 0.55 ? Color.black.opacity(0.72) : Self.foil
        let inset = rect.width * 0.06
        context.stroke(Path(rect.insetBy(dx: inset, dy: inset)), with: .color(ink.opacity(0.55)), lineWidth: 0.6)
        guard !title.isEmpty else { return }
        let size = max(7, rect.width * 0.105), width = rect.width * 0.76
        func set(_ words: String, _ size: Double) -> GraphicsContext.ResolvedText {
            context.resolve(Text(verbatim: words).font(font(Self.stampFace, size: size)).foregroundStyle(ink))
        }
        // As small as its longest word needs to stand on one line.
        let words: [String] = title.components(separatedBy: " ")
        let longest = words.max { $0.count < $1.count } ?? ""
        let needed = longest.count < Self.shortWord ? 0 : set(longest, size).measure(in: CGSize(width: Double.infinity, height: .infinity)).width
        let text = set(title, needed > width ? size * width / needed * 0.98 : size)
        context.draw(text, in: CGRect(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.16,
                                      width: width, height: rect.height * 0.55))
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
        letter(clipped, ink, in: rect)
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

    /// A spine seen from afar: its colour, and the round of its back.
    static func drawFarSpine(_ colour: RGB, _ context: GraphicsContext, in rect: CGRect) {
        context.fill(Path(rect), with: .color(colour.color))
        context.fill(Path(rect), with: .linearGradient(farRound, startPoint: rect.origin, endPoint: CGPoint(x: rect.maxX, y: rect.minY)))
    }

    private static let farRound = Gradient(stops: [.init(color: .black.opacity(0.38), location: 0), .init(color: .white.opacity(0.16), location: 0.3),
                                                   .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.32), location: 1)])

    /// The cover's left edge, faintly, as if its picture went on round the spine.
    private func drawWrap(_ context: GraphicsContext, _ picture: CGImage, in rect: CGRect) {
        let edge = CGRect(x: 0, y: 0, width: max(2, picture.width / 22), height: picture.height)
        guard let strip = picture.cropping(to: edge) else { return }
        var faint = context
        faint.opacity = 0.4
        faint.draw(Image(decorative: strip, scale: 1), in: rect)
    }

    /// How the title is written on a back of this size; nil where none is.
    func lettering(on back: CGSize, scale: Double) -> SpineLetters.Style? {
        guard back.width >= Self.narrowestTitled, !title.isEmpty else { return nil }
        let size = min(max(back.width * 0.56, Self.letterSizes.lowerBound), Self.letterSizes.upperBound)
        // To a quarter of a point and a whole one: backs that are nearly alike share their letters.
        return SpineLetters.Style(text: title, face: isLatin ? Self.faces[Int(id.magnitude % UInt64(Self.faces.count))] : nil,
                                  size: (size * 4).rounded() / 4, smallest: Self.smallestShrunk, room: (back.height - 20).rounded(), scale: max(scale, 1))
    }

    private func letter(_ context: GraphicsContext, _ ink: Color, in rect: CGRect) {
        let scale = max(context.environment.displayScale, 1)
        guard let title = lettering(on: rect.size, scale: scale).flatMap(SpineLetters.title) else { return }
        func whole(_ x: Double) -> Double { (x * scale).rounded() / scale }
        var turned = context
        turned.translateBy(x: whole(rect.midX + title.size.height / 2), y: whole(rect.minY + 9))
        turned.rotate(by: .degrees(90))
        let place = CGRect(origin: .zero, size: title.size)
        turned.clipToLayer { $0.draw(Image(decorative: title.image, scale: scale), in: place) }
        turned.fill(Path(place), with: .color(ink))
    }

    /// The Latin faces have no Greek, Cyrillic or Chinese letters to match; those titles get the system's serif.
    private var isLatin: Bool { title.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x2000..<0x2070).contains($0.value) } }

    private func font(_ face: String, size: CGFloat) -> Font {
        isLatin ? .custom(face, fixedSize: size) : .system(size: size, weight: .semibold, design: .serif)
    }
}
