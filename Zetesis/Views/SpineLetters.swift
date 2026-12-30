import AppKit
import SwiftUI

/// The titles on the backs of the books, each written once and kept as a picture: a shelf is drawn again for every book
/// the pointer goes over, and to write forty titles takes longer than all the rest of it.
enum SpineLetters {
    struct Title: Sendable {
        /// Its letters in white; the shelf gives them their colour.
        let image: CGImage
        /// In points.
        let size: CGSize
    }

    /// What a title is written like. Two books of one title on backs of one size have the same picture.
    struct Style: Hashable {
        let text: String
        /// A face of the system; nil for its serif, which has the letters that the Latin faces lack.
        let face: String?
        /// The size the back asks for, and the smallest that a long title may be set in.
        let size: Double, smallest: Double
        /// The length of the back.
        let room: Double
        /// Pixels to a point.
        let scale: Double
    }

    /// The cache takes objects only.
    private final class Kept {
        let title: Title?
        init(_ title: Title?) { self.title = title }
    }

    private final class Key: NSObject {
        let style: Style
        init(_ style: Style) { self.style = style }
        override var hash: Int { style.hashValue }
        override func isEqual(_ other: Any?) -> Bool { (other as? Key)?.style == style }
    }

    /// NSCache may be asked from any thread.
    nonisolated(unsafe) private static let kept: NSCache<Key, Kept> = {
        let cache = NSCache<Key, Kept>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    static func title(_ style: Style) -> Title? {
        let key = Key(style)
        if let known = kept.object(forKey: key) { return known.title }
        let made = write(style)
        kept.setObject(Kept(made), forKey: key, cost: made.map { $0.image.bytesPerRow * $0.image.height } ?? 1)
        return made
    }

    /// Writes those that are not written yet, side by side: the first drawing of a shelf waits for all of them.
    static func prepare(_ styles: [Style]) {
        let missing = Set(styles).filter { kept.object(forKey: Key($0)) == nil }.map(\.self)
        guard missing.count > 1 else { return }
        DispatchQueue.concurrentPerform(iterations: missing.count) { _ = title(missing[$0]) }
    }

    private static func write(_ style: Style) -> Title? {
        var line = set(style, style.size), width = CTLineGetTypographicBounds(line, nil, nil, nil)
        if width > style.room, style.size > style.smallest {
            line = set(style, max(style.size * style.room / width * 0.98, style.smallest))
            width = CTLineGetTypographicBounds(line, nil, nil, nil)
        }
        // Too long for the back all the same: it ends in "…".
        if width > style.room, let short = CTLineCreateTruncatedLine(line, style.room, .end, set(style, style.smallest, "…")) { line = short }
        var (ascent, descent) = (CGFloat.zero, CGFloat.zero)
        width = min(CTLineGetTypographicBounds(line, &ascent, &descent, nil), style.room)
        let wide = Int((width * style.scale).rounded(.up)) + 2, high = Int(((ascent + descent) * style.scale).rounded(.up)) + 2
        guard width > 0, let context = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: style.scale, y: style.scale)
        context.textPosition = CGPoint(x: 1 / style.scale, y: descent + 1 / style.scale)
        CTLineDraw(line, context)
        return context.makeImage().map { Title(image: $0, size: CGSize(width: Double(wide) / style.scale, height: Double(high) / style.scale)) }
    }

    private static func set(_ style: Style, _ size: Double, _ text: String? = nil) -> CTLine {
        let letters: [NSAttributedString.Key: Any] = [.font: font(style.face, size), .foregroundColor: NSColor.white]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text ?? style.text, attributes: letters))
    }

    private static func font(_ face: String?, _ size: Double) -> NSFont {
        if let face, let font = NSFont(name: face, size: size) { return font }
        let plain = NSFont.systemFont(ofSize: size, weight: .semibold)
        return plain.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? plain
    }
}
