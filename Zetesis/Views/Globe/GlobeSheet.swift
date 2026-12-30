import CoreGraphics
import Foundation

/// All covers on one sheet, so that the books of the globe are drawn in one go.
struct GlobeSheet: Sendable {
    let image: CGImage?
    /// Where each book's cover is: its left foot and its right top, from the sheet's left top.
    let places: [Int64: (low: SIMD2<Float>, high: SIMD2<Float>)]
    /// A white point.
    let blank: SIMD2<Float>

    static let empty = GlobeSheet(image: nil, places: [:], blank: .zero)
    /// The sides of a cover of the globe, and of the one book in the hand, in pixels.
    static let small = (width: 88, height: 124), large = (width: 460, height: 640)
    private static let widest = 8192

    init(image: CGImage?, places: [Int64: (low: SIMD2<Float>, high: SIMD2<Float>)], blank: SIMD2<Float>) {
        (self.image, self.places, self.blank) = (image, places, blank)
    }

    /// Reads the covers one after the other: a sheet needs them small, and that is quick.
    static func make(_ books: [(id: Int64, key: String)], cell: (width: Int, height: Int), store: CoverStore) -> GlobeSheet {
        let columns = max(min(widest / cell.width, books.count + 1), 1), rows = books.count / columns + 1
        let (width, height) = (columns * cell.width, rows * cell.height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return .empty }
        context.interpolationQuality = .high
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        var places: [Int64: (low: SIMD2<Float>, high: SIMD2<Float>)] = [:]
        // The first cell stays white.
        for (n, book) in books.enumerated() {
            guard !Task.isCancelled else { return .empty }
            guard let picture = store.picture(for: book.key, side: cell.height) else { continue }
            let (x, y) = ((n + 1) % columns * cell.width, (n + 1) / columns * cell.height)
            context.draw(picture, in: CGRect(x: x, y: height - y - cell.height, width: cell.width, height: cell.height))
            let (left, right) = ((Float(x) + 1) / Float(width), Float(x + cell.width - 1) / Float(width))
            places[book.id] = (SIMD2(left, Float(y + cell.height - 1) / Float(height)), SIMD2(right, (Float(y) + 1) / Float(height)))
        }
        return GlobeSheet(image: context.makeImage(), places: places,
                          blank: SIMD2(Float(cell.width) / 2 / Float(width), Float(cell.height) / 2 / Float(height)))
    }
}
