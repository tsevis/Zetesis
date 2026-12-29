import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Finds the cover of a PDF and what a shelf needs to know about it.
enum CoverMaker {
    /// Longest side of the kept picture, in pixels.
    static let side = 640
    /// Some PDFs open with a page of text or a blank one; the cover is looked for this far in.
    private static let pagesTried = 4
    /// A white page with more text than this is a page of the book, not its title page.
    private static let titlePageCharacters = 400
    /// Lettering narrower than this share of the cover is a library's label, not a title.
    private static let titleWidth: CGFloat = 0.22
    /// Ornate lettering is often misread; below this a title is worse than none.
    private static let sureReading: Float = 0.9
    private static let quality = 0.82

    struct Made: Sendable {
        let traits: CoverTraits
        /// JPEG data; nil when no page of the book looks like a cover.
        let picture: Data?
    }

    /// nil when the file cannot be read as a PDF.
    static func make(pdf: URL, book: Book) -> Made? {
        guard let document = PDFDocument(url: pdf), !document.isLocked else { return nil }
        var titlePage: (image: CGImage, analysis: CoverAnalysis, page: PDFPage)?
        for index in 0..<min(pagesTried, document.pageCount) {
            guard let page = document.page(at: index), let image = picture(of: page),
                  let analysis = analysis(of: image) else { continue }
            if !analysis.isPaper { return made(image, analysis, page, book) }
            if titlePage == nil, !analysis.isBlank, (page.string?.count ?? 0) < titlePageCharacters {
                titlePage = (image, analysis, page)
            }
        }
        if let titlePage { return made(titlePage.image, titlePage.analysis, titlePage.page, book) }
        let cloth = CoverTraits.cloth(seed: book.id)
        let height = document.page(at: 0).flatMap { CoverTraits.height(points: size(of: $0).height) }
        return Made(traits: CoverTraits(kind: .missing, aspect: cloth.aspect, height: height, mean: cloth.mean,
                                        spine: cloth.spine, label: nil), picture: nil)
    }

    /// A page as it is, for a paper, which has no cover: its first page is known by what is written there.
    static func page(_ number: Int, of pdf: URL) -> Data? {
        guard let document = PDFDocument(url: pdf), !document.isLocked,
              let page = document.page(at: number - 1) ?? document.page(at: 0) else { return nil }
        return picture(of: page).flatMap(jpeg)
    }

    private static func made(_ image: CGImage, _ analysis: CoverAnalysis, _ page: PDFPage, _ book: Book) -> Made {
        let isBinding = analysis.isBlank || (analysis.isBareBinding && !hasTitle(image))
        let label = !isBinding && ShelfLabel.isCode(book.title) ? title(on: image) : nil
        let traits = CoverTraits(
            kind: isBinding ? .binding : .cover, aspect: Double(image.width) / Double(max(image.height, 1)),
            height: CoverTraits.height(points: size(of: page).height), mean: analysis.mean, spine: analysis.spine, label: label)
        return Made(traits: traits, picture: jpeg(image))
    }

    private static func size(of page: PDFPage) -> CGSize {
        let box = page.bounds(for: .cropBox).size
        return page.rotation % 180 == 0 ? box : CGSize(width: box.height, height: box.width)
    }

    static func picture(of page: PDFPage, side: Int = side) -> CGImage? {
        let box = size(of: page)
        guard box.width > 1, box.height > 1 else { return nil }
        let scale = CGFloat(side) / max(box.width, box.height)
        let (width, height) = (max(Int(box.width * scale), 1), max(Int(box.height * scale), 1))
        guard let context = context(width, height) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)
        return context.makeImage()
    }

    static func analysis(of image: CGImage) -> CoverAnalysis? {
        let side = CoverAnalysis.side
        guard let context = context(side, side) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return nil }
        let bytes = data.assumingMemoryBound(to: UInt8.self), stride = context.bytesPerRow
        return CoverAnalysis(pixels: (0..<side * side).map { i in
            let at = (i / side) * stride + (i % side) * 4
            return RGB(r: Double(bytes[at]) / 255, g: Double(bytes[at + 1]) / 255, b: Double(bytes[at + 2]) / 255)
        })
    }

    private static func context(_ width: Int, _ height: Int) -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.interpolationQuality = .high
        return context
    }

    private static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(target) ? data as Data : nil
    }

    // MARK: - Lettering

    static func hasTitle(_ image: CGImage) -> Bool {
        let request = VNDetectTextRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).contains { $0.boundingBox.width > titleWidth }
    }

    /// The largest lettering on the cover, read on this Mac; nil when nothing is clear enough.
    static func title(on image: CGImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let lines = (request.results ?? []).compactMap { line in
            line.topCandidates(1).first.map { (text: $0.string, confidence: $0.confidence, box: line.boundingBox) }
        }.filter { $0.confidence >= sureReading && $0.box.width > titleWidth && $0.text.count(where: \.isLetter) >= 3 }
        guard let tallest = lines.map(\.box.height).max() else { return nil }
        // The title's lines are all in large type; the rest is the author, the publisher, the year.
        let title = lines.filter { $0.box.height > tallest * 0.6 }.sorted { $0.box.maxY > $1.box.maxY }.prefix(3)
        return title.map(\.text).joined(separator: " ")
    }
}
