import SwiftUI

/// The photograph of a library in several sizes: from afar the large one would shimmer, and take long to draw.
struct HallPhotograph: Sendable {
    /// One size of it, with its pixels to a centimetre.
    struct Level: Sendable {
        let image: CGImage, density: Double
    }

    /// From the smallest to the photograph itself.
    let levels: [Level]
    let shade: CGImage?

    private static let densities = [0.9, 2.2, 5.0]
    @MainActor private static var made: [String: HallPhotograph] = [:]

    func level(for density: Double) -> Level? { levels.first { $0.density >= density * 0.85 } ?? levels.last }

    /// Read once for each library, by day and by night.
    @MainActor
    static func read(_ style: LibraryStyle, isDark: Bool) async -> HallPhotograph {
        let name = style.photograph(isDark: isDark)
        if let one = made[name] { return one }
        guard let whole = picture(name, "jpg") else { return HallPhotograph(levels: [], shade: nil) }
        let shade = picture(style.shade(isDark: isDark), "png")
        let one = await Task.detached(priority: .userInitiated) { HallPhotograph(levels: Self.levels(of: whole), shade: shade) }.value
        made = made.count > 2 ? [name: one] : made.merging([name: one]) { _, new in new }
        return one
    }

    @MainActor
    private static func picture(_ name: String, _ ext: String) -> CGImage? {
        Brand.resource(name, ext).cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    private static func levels(of whole: CGImage) -> [Level] {
        let width = HallPlan.bay * Double(HallPlan.baysInPicture), full = Double(whole.width) / width
        let sizes = densities.filter { $0 < full } + [full]
        // The full size too: drawn anew it is decoded once, and not each time it is seen.
        return sizes.compactMap { density in
            drawn(whole, width: Int((width * density).rounded()), height: Int((HallPlan.storey * density).rounded())).map { Level(image: $0, density: density) }
        }
    }

    private static func drawn(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
