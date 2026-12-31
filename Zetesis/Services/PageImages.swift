import CoreGraphics
import Foundation

/// The pictures drawn on one page of a PDF: how much of the page they cover, and how fine they are.
struct PageImages: Sendable {
    /// Of the page's area; pictures that overlap count twice, so it can pass 1.
    let cover: Double
    /// Dots to the inch of the finest picture that takes a fair share of the page.
    let dpi: Double
    let isColour: Bool

    /// A picture smaller than this share of the page is an ornament, not the page.
    private static let fairShare = 0.1
    /// Forms inside forms are followed this deep; a file made to go deeper is not followed further.
    private static let deepest = 4
    /// So many forms are followed on a page: one that draws itself many times over would never end.
    private static let mostForms = 500
    /// Finer than any scanner; a file may say anything.
    private static let finest = 10_000.0

    static func survey(_ page: CGPDFPage) -> PageImages {
        let box = page.getBoxRect(.cropBox), area = Double(box.width * box.height)
        guard area > 0 else { return PageImages(cover: 0, dpi: 0, isColour: false) }
        let found = Found()
        scan(CGPDFContentStreamCreateWithPage(page), into: found)
        let fair = found.pictures.filter { $0.area >= area * fairShare }
        let counted = fair.isEmpty ? found.pictures : fair
        return PageImages(cover: found.pictures.reduce(0) { $0 + $1.area } / area,
                          dpi: counted.map(\.dpi).max() ?? 0, isColour: counted.contains(where: \.isColour))
    }

    // MARK: - Reading the page's drawing

    private struct Picture {
        let area, dpi: Double
        let isColour: Bool
    }

    private final class Found {
        var pictures: [Picture] = []
        var matrices: [CGAffineTransform] = [.identity]
        var depth = 0, forms = 0
        var matrix: CGAffineTransform {
            get { matrices[matrices.count - 1] }
            set { matrices[matrices.count - 1] = newValue }
        }
    }

    /// Follows the page's drawing for where it changes its measure and where it draws a picture.
    private static func scan(_ stream: CGPDFContentStreamRef, into found: Found) {
        defer { CGPDFContentStreamRelease(stream) }
        guard let table = CGPDFOperatorTableCreate() else { return }
        defer { CGPDFOperatorTableRelease(table) }
        CGPDFOperatorTableSetCallback(table, "q") { _, info in
            let found = PageImages.found(info)
            found.matrices.append(found.matrix)
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, info in
            let found = PageImages.found(info)
            if found.matrices.count > 1 { found.matrices.removeLast() }
        }
        CGPDFOperatorTableSetCallback(table, "cm") { scanner, info in
            var numbers = [CGPDFReal](repeating: 0, count: 6)
            for index in (0..<6).reversed() where !CGPDFScannerPopNumber(scanner, &numbers[index]) { return }
            let found = PageImages.found(info)
            found.matrix = CGAffineTransform(a: numbers[0], b: numbers[1], c: numbers[2], d: numbers[3],
                                             tx: numbers[4], ty: numbers[5]).concatenating(found.matrix)
        }
        CGPDFOperatorTableSetCallback(table, "Do") { scanner, info in
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(scanner, &name), let name else { return }
            let stream = CGPDFScannerGetContentStream(scanner)
            var object: CGPDFStreamRef?
            guard let entry = CGPDFContentStreamGetResource(stream, "XObject", name),
                  CGPDFObjectGetValue(entry, .stream, &object), let object else { return }
            PageImages.draw(object, within: stream, into: PageImages.found(info))
        }
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(found).toOpaque())
        CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
    }

    private static func found(_ info: UnsafeMutableRawPointer?) -> Found {
        Unmanaged<Found>.fromOpaque(info!).takeUnretainedValue()
    }

    /// A picture is measured; a form, which may hold pictures, is followed.
    private static func draw(_ object: CGPDFStreamRef, within stream: CGPDFContentStreamRef, into found: Found) {
        guard let dictionary = CGPDFStreamGetDictionary(object) else { return }
        var kind: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(dictionary, "Subtype", &kind), let kind else { return }
        switch String(cString: kind) {
        case "Image": measure(dictionary, into: found)
        case "Form" where found.depth < deepest && found.forms < mostForms:
            // The form has a pile of its own: whatever it takes off, the page finds its measure as it was.
            let outside = found.matrices
            found.matrices = [formMatrix(dictionary).concatenating(found.matrix)]
            (found.depth, found.forms) = (found.depth + 1, found.forms + 1)
            scan(CGPDFContentStreamCreateWithStream(object, resources(of: dictionary), stream), into: found)
            found.depth -= 1
            found.matrices = outside
        default: break
        }
    }

    /// The names a form draws by. One without any uses those of the page, which are asked where a name is not found.
    private static func resources(of form: CGPDFDictionaryRef) -> CGPDFDictionaryRef {
        var own: CGPDFDictionaryRef?
        return CGPDFDictionaryGetDictionary(form, "Resources", &own) ? own ?? form : form
    }

    private static func formMatrix(_ dictionary: CGPDFDictionaryRef) -> CGAffineTransform {
        var array: CGPDFArrayRef?
        guard CGPDFDictionaryGetArray(dictionary, "Matrix", &array), let array, CGPDFArrayGetCount(array) == 6 else {
            return .identity
        }
        var numbers = [CGPDFReal](repeating: 0, count: 6)
        for index in 0..<6 where !CGPDFArrayGetNumber(array, index, &numbers[index]) { return .identity }
        return CGAffineTransform(a: numbers[0], b: numbers[1], c: numbers[2], d: numbers[3], tx: numbers[4], ty: numbers[5])
    }

    /// A picture is drawn into the unit square, which the page's measure stretches to its place.
    private static func measure(_ dictionary: CGPDFDictionaryRef, into found: Found) {
        var wide: CGPDFInteger = 0, high: CGPDFInteger = 0
        guard CGPDFDictionaryGetInteger(dictionary, "Width", &wide), CGPDFDictionaryGetInteger(dictionary, "Height", &high),
              wide > 0, high > 0 else { return }
        let matrix = found.matrix
        let across = Double(hypot(matrix.a, matrix.b)), up = Double(hypot(matrix.c, matrix.d))
        guard across > 0, up > 0, (across * up).isFinite else { return }
        let dpi = min(max(Double(wide) / across, Double(high) / up) * 72, finest)
        found.pictures.append(Picture(area: across * up, dpi: dpi, isColour: isColour(dictionary)))
    }

    private static func isColour(_ dictionary: CGPDFDictionaryRef) -> Bool {
        var isMask: CGPDFBoolean = 0, bits: CGPDFInteger = 8
        if CGPDFDictionaryGetBoolean(dictionary, "ImageMask", &isMask), isMask != 0 { return false }
        if CGPDFDictionaryGetInteger(dictionary, "BitsPerComponent", &bits), bits == 1 { return false }
        var name: UnsafePointer<CChar>?
        if CGPDFDictionaryGetName(dictionary, "ColorSpace", &name), let name {
            return !["DeviceGray", "CalGray", "G"].contains(String(cString: name))
        }
        var array: CGPDFArrayRef?
        guard CGPDFDictionaryGetArray(dictionary, "ColorSpace", &array), let array,
              CGPDFArrayGetName(array, 0, &name), let name else { return false }
        switch String(cString: name) {
        case "CalGray": return false
        case "ICCBased":
            var profile: CGPDFStreamRef?, channels: CGPDFInteger = 3
            guard CGPDFArrayGetStream(array, 1, &profile), let profile, let about = CGPDFStreamGetDictionary(profile),
                  CGPDFDictionaryGetInteger(about, "N", &channels) else { return true }
            return channels > 1
        default: return true
        }
    }
}
