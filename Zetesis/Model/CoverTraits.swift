import Foundation

/// A colour in sRGB, 0...1 per channel.
struct RGB: Codable, Hashable, Sendable {
    let r, g, b: Double

    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    var saturation: Double {
        let top = max(r, g, b)
        return top > 0 ? (top - min(r, g, b)) / top : 0
    }
    /// 0..<1 around the colour wheel.
    var hue: Double {
        let top = max(r, g, b), range = top - min(r, g, b)
        guard range > 0 else { return 0 }
        let sector = top == r ? (g - b) / range : top == g ? 2 + (b - r) / range : 4 + (r - g) / range
        return (sector / 6 + 1).truncatingRemainder(dividingBy: 1)
    }

    static func mean(_ colours: some Collection<RGB>) -> RGB {
        let n = Double(max(colours.count, 1))
        return RGB(r: colours.reduce(0) { $0 + $1.r } / n, g: colours.reduce(0) { $0 + $1.g } / n,
                   b: colours.reduce(0) { $0 + $1.b } / n)
    }
}

/// What a shelf needs to know about a book's cover before its picture is loaded.
struct CoverTraits: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// A picture that shows what the book is.
        case cover
        /// A picture of a bare binding: the shelf stamps the title on it.
        case binding
        /// No picture: the shelf draws a cloth binding.
        case missing
    }

    let kind: Kind
    /// Width over height.
    let aspect: Double
    /// Height of the page in the PDF, nil when it says nothing believable.
    let height: Double?
    let mean: RGB
    /// The colour of the spine.
    let spine: RGB
    /// The title as read from the cover, for books whose file name is only a code.
    let label: String?

    static let defaultAspect = 0.72
    static let defaultHeight = 24.0
    /// Pages of scans are often measured in pixels; outside these centimetres the figure is not a book's.
    static let believableHeights = 13.0...42.0

    static func height(points: Double) -> Double? {
        let cm = points / 72 * 2.54
        return believableHeights.contains(cm) ? cm : nil
    }

    /// For books without a picture; `seed` picks the cloth, so a book keeps its colour.
    static func cloth(seed: Int64) -> CoverTraits {
        let colour = cloths[Int(seed.magnitude % UInt64(cloths.count))]
        return CoverTraits(kind: .missing, aspect: defaultAspect, height: nil, mean: colour, spine: colour, label: nil)
    }

    /// The same book in the cloths of today: what the disk keeps may have been dyed by an earlier version.
    func dyed(seed: Int64) -> CoverTraits {
        guard kind == .missing else { return self }
        let colour = Self.cloth(seed: seed).spine
        return CoverTraits(kind: kind, aspect: aspect, height: height, mean: colour, spine: colour, label: label)
    }

    private static let cloths = [
        RGB(r: 0.42, g: 0.16, b: 0.14), RGB(r: 0.14, g: 0.26, b: 0.34), RGB(r: 0.22, g: 0.31, b: 0.22),
        RGB(r: 0.40, g: 0.42, b: 0.44), RGB(r: 0.27, g: 0.22, b: 0.32), RGB(r: 0.58, g: 0.24, b: 0.17),
    ]
}

/// Reads a page's small copy: is it a cover, a bare binding, or paper?
struct CoverAnalysis {
    /// Side of the square grid of pixels the page is reduced to.
    static let side = 64
    private static let paperLuminance = 0.84
    private static let colourful = 0.25
    /// Share of colourful pixels that makes a white page a designed cover.
    private static let colourShare = 0.015
    private static let blankDetail = 0.004
    private static let bindingDetail = 0.0125

    /// `side` × `side` pixels, row by row from the top.
    let pixels: [RGB]

    var mean: RGB { RGB.mean(pixels) }

    /// How much neighbouring pixels differ: near zero on cloth, high on lettering and pictures.
    /// The outer tenth is left out, since scans show the edge of the book there.
    var detail: Double {
        let inset = Self.side / 10, range = inset..<(Self.side - inset - 1)
        var sum = 0.0
        for y in range {
            for x in range {
                let here = pixels[y * Self.side + x].luminance
                sum += abs(here - pixels[y * Self.side + x + 1].luminance)
                    + abs(here - pixels[(y + 1) * Self.side + x].luminance)
            }
        }
        return sum / Double(2 * range.count * range.count)
    }

    /// White paper with little or no colour: a text page, a title page or a blank one.
    var isPaper: Bool {
        let strong = pixels.count { $0.saturation > Self.colourful && $0.luminance < 0.9 }
        return mean.luminance > Self.paperLuminance && Double(strong) / Double(pixels.count) < Self.colourShare
    }

    var isBlank: Bool { detail < Self.blankDetail }
    /// Cloth or leather with little on it. Dim lettering can still hide here: CoverMaker looks for it.
    var isBareBinding: Bool { !isPaper && detail < Self.bindingDetail }

    /// The left edge of the cover, or its most colourful part where the edge is only a white margin.
    var spine: RGB {
        let edge = RGB.mean((0..<Self.side).flatMap { y in pixels[(y * Self.side)..<(y * Self.side + 3)] })
        guard edge.luminance > 0.8, edge.saturation < 0.14 else { return edge }
        let bands: [RGB] = stride(from: 0, to: pixels.count, by: Self.side * 4).flatMap { row in
            stride(from: 0, to: Self.side, by: 4).map { x in block(at: row + x) }
        }
        let strongest = bands.max { Self.strength($0) < Self.strength($1) }
        guard let strongest, strongest.saturation > 0.2 else { return edge }
        return strongest
    }

    /// The mean colour of the four by four pixels that start at `first`.
    private func block(at first: Int) -> RGB {
        RGB.mean((0..<4).flatMap { y in
            let start = first + y * Self.side
            return pixels[start..<(start + 4)]
        })
    }

    private static func strength(_ colour: RGB) -> Double {
        colour.saturation * max(colour.r, colour.g, colour.b)
    }
}
