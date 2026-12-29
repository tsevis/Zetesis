import CoreGraphics

/// Whether a picture of a cover shows anything: many old books are photographed in plain cloth, without a title.
enum CoverPicture {
    private static let side = 48
    /// How far the greys of a cover with something on it stray from their mean, of 255. Cloth alone gives less.
    static let plainest = 8.0

    static func isPlain(_ image: CGImage) -> Bool { spread(of: image).map { $0 < plainest } ?? false }

    static func spread(of image: CGImage) -> Double? {
        var greys = [UInt8](repeating: 0, count: side * side)
        let isDrawn = greys.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            // The edges, where a photograph shows the table, stay out.
            let margin = Double(side) / 8, whole = Double(side) + 2 * margin
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: -margin, y: -margin, width: whole, height: whole))
            return true
        }
        guard isDrawn else { return nil }
        let mean = greys.reduce(0.0) { $0 + Double($1) } / Double(greys.count)
        return (greys.reduce(0.0) { $0 + (Double($1) - mean) * (Double($1) - mean) } / Double(greys.count)).squareRoot()
    }
}
