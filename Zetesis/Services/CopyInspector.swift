import CoreGraphics
import Foundation

/// Reads what a book's file tells of its copy (CopyFacts). A few pages are looked at, none is drawn.
enum CopyInspector {
    /// Pages looked at, spread through the book.
    static let sampled = 7
    /// Pictures over this much of a page make it a picture of paper.
    static let scanned = 0.6

    /// Nil when the file is not there, as when the library's disk is away.
    static func facts(of file: URL, indexedPages: Int) -> CopyFacts? {
        guard let about = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let bytes = about.fileSize else { return nil }
        let onDisk = about.contentModificationDate
        guard file.pathExtension.lowercased() == "pdf", let document = CGPDFDocument(file as CFURL),
              document.isUnlocked || document.unlockWithPassword("") else {
            return CopyFacts(bytes: Int64(bytes), pages: indexedPages, make: .unknown, made: onDisk)
        }
        return CopyFacts(bytes: Int64(bytes), pages: document.numberOfPages, make: make(of: document),
                         made: stamped(in: document) ?? onDisk)
    }

    private static func make(of document: CGPDFDocument) -> CopyFacts.Make {
        let looked = pagesToLook(document.numberOfPages).compactMap { document.page(at: $0) }.map(PageImages.survey)
        guard !looked.isEmpty else { return .unknown }
        let scans = looked.filter { $0.cover >= scanned && $0.dpi > 0 }
        guard scans.count * 2 > looked.count else { return .typeset }
        let dots = scans.map(\.dpi).sorted()
        return .scan(dpi: Int(dots[dots.count / 2].rounded()), isColour: scans.count { $0.isColour } * 2 > scans.count)
    }

    /// Page numbers from 1, away from the covers, which are often made differently from the rest.
    static func pagesToLook(_ pages: Int) -> [Int] {
        guard pages > sampled + 2 else { return Array(1...max(pages, 1)) }
        return (1...sampled).map { 1 + $0 * (pages - 1) / (sampled + 1) }
    }

    /// The PDF's own date, written as D:YYYYMMDDHHmmSS and often shorter.
    private static func stamped(in document: CGPDFDocument) -> Date? {
        var text: CGPDFStringRef?
        guard let info = document.info, CGPDFDictionaryGetString(info, "CreationDate", &text), let text,
              let written = CGPDFStringCopyTextString(text) as String? else { return nil }
        let digits = written.drop { !$0.isNumber }.prefix { $0.isNumber }
        guard digits.count >= 4, let year = Int(digits.prefix(4)), (1990...2100).contains(year) else { return nil }
        func part(_ from: Int, or fallback: Int) -> Int {
            digits.count >= from + 2 ? Int(digits.dropFirst(from).prefix(2)) ?? fallback : fallback
        }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: part(4, or: 1), day: part(6, or: 1)))
    }
}
