import Foundation

/// A page of a book, or a chapter or piece of one that has no pages.
struct PageText {
    let source: String, page: Int, text: String
    var images: [String] = []

    var json: JSONValue {
        .object(JSONObject([("src", .string(source)), ("page", .number(page)), ("text", .string(text)), ("images", .strings(images))]))
    }
}

/// Reads the text of a book's file, page by page, as Engine/extract.py does.
struct BookReader {
    private static let pdfSeconds = 600.0, converterSeconds = 300.0
    private static let pieceLength = 3000
    /// A page with less text than this has none.
    static let minPage = 3
    /// An EPUB entry inflating past this is a zip bomb, not a chapter.
    private static let maxEntry = 20_000_000
    /// All the chapters of one EPUB together: what is past this is not read.
    private static let maxChapters = 100_000_000

    let home: EngineHome

    /// The pages of a file, or nil when it is no kind of book. A PDF is read by pdfText, for its count of pages.
    func pages(_ file: PosixPath) throws -> [PageText]? {
        switch file.kind {
        case ".md": try markdown(file)
        case ".epub": try epub(file)
        case ".txt": Self.pieces(Decoding.text(try file.contents(upTo: HelperProgram.maxOutput), limit: HelperProgram.maxOutput))
        case ".djvu": Self.pages("djvu", Decoding.text(try home.programs.output(["djvutxt", file.text], timeout: Self.pdfSeconds, check: true),
                                                       limit: HelperProgram.maxOutput))
        case ".docx", ".doc", ".rtf", ".odt":
            Self.pieces(String(decoding: try home.programs.output(["textutil", "-convert", "txt", "-stdout", file.text],
                                                                  timeout: Self.converterSeconds, check: true), as: UTF8.self))
        default: nil
        }
    }

    func pdfText(_ file: PosixPath) throws -> String {
        try PDFTools(home: home).run("pdftotext", ["-q", "-enc", "UTF-8", file.text, "-"], appFlag: "--text", file, seconds: Self.pdfSeconds)
    }

    /// The pages of a text that a form feed separates.
    static func pages(_ source: String, _ text: String) -> [PageText] {
        text.pages.enumerated().compactMap { n, page in
            let text = page.stripped
            return text.codePoints >= minPage ? PageText(source: source, page: n + 1, text: text) : nil
        }
    }

    private static func pieces(_ text: String) -> [PageText] {
        let scalars = text.unicodeScalars
        var found: [PageText] = [], at = scalars.startIndex, page = 0
        while at < scalars.endIndex {
            let end = scalars.index(at, offsetBy: pieceLength, limitedBy: scalars.endIndex) ?? scalars.endIndex
            page += 1
            if !scalars[at..<end].allSatisfy(\.isPythonSpace) { found.append(PageText(source: "txt", page: page, text: String(scalars[at..<end]))) }
            at = end
        }
        return found
    }

    // MARK: Markdown

    /// A converter's Markdown in pieces, each with the page that its pictures' names and its marks tell.
    private func markdown(_ file: PosixPath) throws -> [PageText] {
        let text = String(decoding: try file.contents(upTo: HelperProgram.maxOutput), as: UTF8.self)
        let folder = PosixPath(home.folders.relative(file.parent) ?? "")
        var found: [PageText] = [], piece: [UInt8] = [], images: [String] = [], page = 1, length = 0

        func finish() {
            let text = String(decoding: Markup.withoutTags(Markup.withoutPictures(piece)), as: UTF8.self).stripped
            if text.codePoints >= Self.minPage || !images.isEmpty { found.append(PageText(source: "md", page: page, text: text, images: images)) }
        }

        for line in text.linesWithEnds {
            let bytes = Array(line.utf8), marked = Self.pageMark(in: line).map { $0 + 1 } ?? page
            if (marked != page && !piece.isEmpty) || length > Self.pieceLength {
                finish()
                (piece, images, length) = ([], [], 0)
            }
            page = marked
            piece += bytes
            length += line.unicodeScalars.count
            images += Markup.pictures(in: bytes).map(\.name).filter { !$0.utf8.contains("://".utf8) && leadsInside(folder / $0) }.map { (folder / $0).text }
        }
        if !piece.isEmpty { finish() }
        return found
    }

    /// The number in "_page_12_" or "<span id="page-12-", whichever comes first. No book has a page of seven digits.
    private static func pageMark(in line: Substring) -> Int? {
        let text = line.unicodeScalars
        var at = text.startIndex
        while let start = text[at...].firstIndex(where: { $0 == "_" || $0 == "<" }) {
            for (opening, closing) in [("_page_", "_"), ("<span id=\"page-", "-")] as [(String, Unicode.Scalar)] where text[start...].starts(with: opening.unicodeScalars) {
                let digits = text[start...].dropFirst(opening.unicodeScalars.count).prefix(while: \.isDecimal)
                if (1...6).contains(digits.count), digits.endIndex < text.endIndex, text[digits.endIndex] == closing {
                    return digits.reduce(0) { $0 * 10 + Int($1.properties.numericValue ?? 0) }
                }
            }
            at = text.index(after: start)
        }
        return nil
    }

    /// False for a path that climbs out of its folder of the library, or starts at the top of the disk.
    private func leadsInside(_ path: PosixPath) -> Bool {
        guard !path.isAbsolute, let named = path.parts.first else { return false }
        var parts: [ExactText] = []
        for part in path.parts {
            if part == "..", let last = parts.last, last != ".." { parts.removeLast() } else { parts.append(part) }
        }
        return parts.first != ".." && (!home.folders.isAdded(named) || parts.first == named)
    }

    // MARK: EPUB

    private func epub(_ file: PosixPath) throws -> [PageText] {
        let zip = try ZipArchive(file)
        return try Self.chapters(zip.entries).enumerated().compactMap { n, chapter in
            let body = Array(String(decoding: try zip.read(chapter, limit: Self.maxEntry), as: UTF8.self).utf8)
            let text = Markup.unescaped(String(decoding: Markup.withoutTags(Markup.withoutUnshown(body)), as: UTF8.self)).cleaned
            return text.codePoints >= Self.minPage ? PageText(source: "epub", page: n + 1, text: text) : nil
        }
    }

    /// The chapters in reading order, as far as they fit. The entries themselves, not their names: two of one name are
    /// read each as itself, at its own size.
    private static func chapters(_ entries: [ZipArchive.Entry]) -> [ZipArchive.Entry] {
        let named = entries.filter { entry in
            let name = entry.name.pythonLowercased
            return entry.size <= maxEntry && [".xhtml", ".html", ".htm"].contains { name.ends(with: $0) }
        }
        let sorted = named.enumerated().sorted { (ExactText($0.element.name), $0.offset) < (ExactText($1.element.name), $1.offset) }.map(\.element)
        var total = 0
        return sorted.filter { total += $0.size; return total <= maxChapters }
    }
}
