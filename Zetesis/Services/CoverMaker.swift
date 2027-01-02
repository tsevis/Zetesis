import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Finds the cover of a PDF and what a shelf needs to know about it.
enum CoverMaker {
    /// Longest side of the kept picture, in pixels.
    static let side = 640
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

    static func make(pdf: URL, book: Book, by artist: PageArtist = .standard) throws(PageArtist.Trouble) -> Made {
        let found = try artist.cover(of: pdf, side: side)
        if let page = found.page, let image = page.image, let analysis = PageDrawing.analysis(of: image) { return made(image, analysis, page, book) }
        let cloth = CoverTraits.cloth(seed: book.id)
        return Made(traits: CoverTraits(kind: .missing, aspect: cloth.aspect, height: found.points.flatMap(CoverTraits.height), mean: cloth.mean,
                                        spine: cloth.spine, label: nil), picture: nil)
    }

    /// A page as it is, for a paper, which has no cover: its first page is known by what is written there.
    static func page(_ number: Int, of pdf: URL, by artist: PageArtist = .standard) throws(PageArtist.Trouble) -> Data? {
        var drawn: DrawnPage?
        try artist.pages([number], of: pdf, side: side) { drawn = $0 }
        return drawn?.image.flatMap(jpeg)
    }

    private static func made(_ image: CGImage, _ analysis: CoverAnalysis, _ page: DrawnPage, _ book: Book) -> Made {
        let isBinding = analysis.isBlank || (analysis.isBareBinding && !hasTitle(image))
        let label = !isBinding && ShelfLabel.isCode(book.title) ? title(on: image) : nil
        let traits = CoverTraits(
            kind: isBinding ? .binding : .cover, aspect: Double(image.width) / Double(max(image.height, 1)),
            height: CoverTraits.height(points: page.points), mean: analysis.mean, spine: analysis.spine, label: label)
        return Made(traits: traits, picture: jpeg(image))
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
