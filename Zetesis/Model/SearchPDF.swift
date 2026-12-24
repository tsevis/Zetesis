import AppKit
import CoreText

/// The search set on A4 pages, as text that can be searched and copied. The pages of AnaZetesis's reports, in the colours of Zetesis.
struct SearchPDF {
    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin = CGSize(width: 82, height: 78)
    private static let ink = NSColor(srgbRed: 0.17, green: 0.145, blue: 0.13, alpha: 1)
    private static let grey = NSColor(srgbRed: 0.42, green: 0.37, blue: 0.33, alpha: 1)
    private static let accent = NSColor(srgbRed: 0.651, green: 0.282, blue: 0.125, alpha: 1)
    /// The title of a book, or the line under it: neither ends a page.
    private static let heading = NSAttributedString.Key("zetesis.heading")

    let record: SearchRecord

    func data() throws -> Data {
        let data = NSMutableData()
        var box = Self.page
        let info = [kCGPDFContextTitle: record.search, kCGPDFContextCreator: "Zetesis"] as CFDictionary
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &box, info) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let text = words, setter = CTFramesetterCreateWithAttributedString(text)
        let area = CGPath(rect: Self.page.insetBy(dx: Self.margin.width, dy: Self.margin.height), transform: nil)
        var start = 0, number = 1
        while start < text.length {
            let whole = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), area, nil)
            let end = Self.end(of: whole, in: text, from: start)
            guard end > start else { throw CocoaError(.fileWriteUnknown) }
            context.beginPDFPage(nil)
            CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(location: start, length: end - start), area, nil), context)
            Self.drawFolio(number, in: context)
            context.endPDFPage()
            (start, number) = (end, number + 1)
        }
        context.closePDF()
        return data as Data
    }

    /// Where a page ends: before the headings that would be left alone at its foot.
    private static func end(of frame: CTFrame, in text: NSAttributedString, from start: Int) -> Int {
        let seen = CTFrameGetVisibleStringRange(frame), end = seen.location + seen.length
        guard end < text.length, let lines = CTFrameGetLines(frame) as? [CTLine] else { return end }
        let kept = lines.reversed().drop { text.attribute(heading, at: CTLineGetStringRange($0).location, effectiveRange: nil) != nil }
        guard let last = kept.first.map(CTLineGetStringRange), last.location + last.length > start else { return end }
        return last.location + last.length
    }

    private static func drawFolio(_ number: Int, in context: CGContext) {
        let folio = CTLineCreateWithAttributedString(set("\(number)", 8.5, colour: grey))
        context.textPosition = CGPoint(x: (page.width - CTLineGetTypographicBounds(folio, nil, nil, nil)) / 2, y: margin.height / 2)
        CTLineDraw(folio, context)
    }

    private var words: NSAttributedString {
        let text = NSMutableAttributedString(attributedString: Self.set(record.search + "\n", 22, .semibold, after: 6))
        text.append(Self.set("Zetesis · \(record.summary)\n", 9.5, colour: Self.grey, after: 12))
        for book in record.books {
            let head = NSMutableAttributedString(attributedString: Self.set(book.title + "\n", 13, .semibold, before: 16, after: 2))
            head.append(Self.set(book.line + "\n", 9.5, colour: Self.grey, after: 6))
            if !book.passages.isEmpty { head.addAttribute(Self.heading, value: true, range: NSRange(location: 0, length: head.length)) }
            text.append(head)
            for passage in book.passages {
                text.append(Self.set("\(passage.label)  ", 9.5, .bold, colour: Self.accent, after: 6))
                for part in passage.parts { text.append(Self.set(part.text, 10.5, part.isMatch ? .bold : .regular, after: 6)) }
                text.append(Self.set("\n", 10.5, after: 6))
            }
        }
        return text
    }

    private static func set(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular, colour: NSColor = ink,
                            before: CGFloat = 0, after: CGFloat = 0) -> NSAttributedString {
        let sans = NSFont.systemFont(ofSize: size, weight: weight)
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.18
        style.paragraphSpacing = after
        style.paragraphSpacingBefore = before
        return NSAttributedString(string: text, attributes: [
            .font: sans.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? sans, .paragraphStyle: style,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour.cgColor])
    }
}
