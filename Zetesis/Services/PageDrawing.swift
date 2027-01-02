import CoreGraphics
import Foundation
import PDFKit

/// A page of a PDF as it was drawn, on its way from `zetesis-draw` to the app.
struct DrawnPage: Codable, Sendable {
    let width: Int, height: Int
    /// Four bytes a pixel, row after row with nothing between them.
    let pixels: Data
    /// The height of the page itself, in points.
    let points: Double

    var image: CGImage? {
        guard width > 0, height > 0, pixels.count == width * height * 4, let source = CGDataProvider(data: pixels as CFData), let space = PageDrawing.space else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: PageDrawing.layout), provider: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// What a PDF has for a cover.
struct FoundCover: Codable, Sendable {
    /// Nil when none of its first pages looks like one.
    let page: DrawnPage?
    /// The height of its first page, in points.
    let points: Double?
}

/// Draws pages of a PDF, in `zetesis-draw` and not in the app: a page can be made to take for ever or to bring down who draws it.
enum PageDrawing {
    /// Some PDFs open with a page of text or a blank one; the cover is looked for this far in.
    private static let pagesTried = 4
    /// A white page with more text than this is a page of the book, not its title page.
    private static let titlePageCharacters = 400
    static let space = CGColorSpace(name: CGColorSpace.sRGB)
    static let layout = CGImageAlphaInfo.noneSkipLast.rawValue

    /// - Parameter before: called before each page that is looked at.
    static func cover(of document: PDFDocument, side: Int, before: () -> Void) -> FoundCover {
        var titlePage: DrawnPage?
        for index in 0..<min(pagesTried, document.pageCount) {
            before()
            guard let page = document.page(at: index), let drawn = draw(page, side: side),
                  let analysis = drawn.image.flatMap(analysis) else { continue }
            if !analysis.isPaper { return FoundCover(page: drawn, points: nil) }
            if titlePage == nil, !analysis.isBlank, (page.string?.count ?? 0) < titlePageCharacters { titlePage = drawn }
        }
        return FoundCover(page: titlePage, points: document.page(at: 0).map { size(of: $0).height })
    }

    private static func size(of page: PDFPage) -> CGSize {
        let box = page.bounds(for: .cropBox).size
        return page.rotation % 180 == 0 ? box : CGSize(width: box.height, height: box.width)
    }

    /// - Parameter side: the longest side of the picture, in pixels.
    static func draw(_ page: PDFPage, side: Int) -> DrawnPage? {
        let box = size(of: page)
        guard box.width > 1, box.height > 1, box.width.isFinite, box.height.isFinite else { return nil }
        let scale = CGFloat(side) / max(box.width, box.height)
        let (width, height) = (max(Int(box.width * scale), 1), max(Int(box.height * scale), 1))
        guard let context = context(width, height) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)
        guard let data = context.data else { return nil }
        return DrawnPage(width: width, height: height, pixels: Data(bytes: data, count: width * height * 4), points: box.height)
    }

    static func analysis(of image: CGImage) -> CoverAnalysis? {
        let side = CoverAnalysis.side
        guard let context = context(side, side) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return nil }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        return CoverAnalysis(pixels: (0..<side * side).map { i in
            RGB(r: Double(bytes[i * 4]) / 255, g: Double(bytes[i * 4 + 1]) / 255, b: Double(bytes[i * 4 + 2]) / 255)
        })
    }

    private static func context(_ width: Int, _ height: Int) -> CGContext? {
        guard let space else { return nil }
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: layout)
        context?.interpolationQuality = .high
        return context
    }
}
