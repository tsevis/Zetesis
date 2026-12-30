import Foundation

/// Reads the pages of a PDF from their pictures, with the app's helper (OCRTool), which asks macOS and, for Greek,
/// Tesseract. The parts that Engine/ocr.py and Engine/mend.py share.
struct PageReader {
    /// What was read of a book. cutShort: what ended the reading before its end; the pages read until then stand.
    struct Found {
        var pages: [Int64: String] = [:], cutShort: String?
    }

    struct NotUnderstood: LocalizedError {
        var errorDescription: String? { "the reader of pictures said something that is not a page" }
    }

    private static let bookSeconds = 3.0 * 3600, infoSeconds = 30.0
    /// Long books get more: far above what a page took in the tests.
    private static let pageSeconds = 30.0
    private static let believable = 0...1_000_000
    /// Tesseract's models for Greek, for English (in Greek books) and for telling scripts apart.
    private static let models: Set<String> = ["ell", "eng", "osd"]
    private static let greek: [ClosedRange<UInt32>] = [0x0370...0x03FF, 0x1F00...0x1FFF]

    private let home: EngineHome, tool: String
    /// Nil when Tesseract is not installed, or without the models that the helper uses.
    private let tesseract: String?

    /// Nil when the app gave no helper.
    init?(home: EngineHome) {
        guard let tool = home.ocrTool, PosixPath(tool).exists else { return nil }
        (self.home, self.tool) = (home, tool)
        tesseract = home.programs.find("tesseract").flatMap { path in
            let said = (try? home.programs.output([path, "--list-langs"], timeout: Self.infoSeconds)) ?? Data()
            let names = String(decoding: said, as: UTF8.self).unicodeScalars.split(whereSeparator: \.isPythonSpace).map { String($0) }
            return Self.models.isSubset(of: names) ? path : nil
        }
    }

    /// What the helper is told for this book. Nil when it must wait for Tesseract: macOS reads no Greek, and its guesses
    /// at a Greek book are worse than nothing.
    func arguments(for book: TextReading.Book) -> [String]? {
        let isGreek = Self.isGreek(book.title)
        guard let tesseract else { return isGreek ? nil : [] }
        return ["--tesseract", tesseract] + (isGreek ? ["--greek"] : [])
    }

    /// Most of the title's letters are Greek (a "λ-calculus" is not a Greek book).
    private static func isGreek(_ title: String) -> Bool {
        let scalars = title.unicodeScalars, letters = scalars.count(where: \.isWordLetter)
        return letters > 0 && scalars.count { scalar in greek.contains { $0.contains(scalar.value) } } * 2 > letters
    }

    func pageCount(_ pdf: PosixPath) throws -> Int {
        let said = try PDFTools(home: home).run("pdfinfo", ["-enc", "UTF-8", pdf.text], appFlag: "--info", pdf, seconds: Self.infoSeconds)
        guard let line = said.lines.first(where: { $0.begins(with: "Pages:") }) else { return 0 }
        // A title with a new line in it can pass for the count.
        guard let count = Int(String(line.dropFirst("Pages:".count)).stripped), Self.believable.contains(count) else { throw NotUnderstood() }
        return count
    }

    /// The pages of these files that have no text of their own.
    func read(_ files: [String], _ arguments: [String]) throws -> Found {
        var found = Found()
        for file in files.map(home.folders.place) where home.folders.holds(file) {
            let more = try read(file, ["--min-chars", "\(Recognition.minText)"] + arguments)
            found.pages.merge(more.pages) { $1 }
            found.cutShort = more.cutShort
            if found.cutShort != nil { break }
        }
        return found
    }

    /// These pages of the PDF, whatever text they have.
    func read(_ pages: [Int64], of pdf: PosixPath, _ arguments: [String]) throws -> Found {
        try read(pdf, ["--min-chars", "\(Recognition.minText)", "--pages", pages.map(String.init).joined(separator: ",")] + arguments)
    }

    private func read(_ pdf: PosixPath, _ arguments: [String]) throws -> Found {
        let seconds = max(Self.bookSeconds, Double(try pageCount(pdf)) * Self.pageSeconds)
        let outcome = try home.programs.run([tool, pdf.text] + arguments, timeout: seconds, keepsErrors: true)
        let pages = try Self.pages(outcome.said)
        let why: String?
        switch outcome.status {
        case 0: why = nil
        case let status?:
            let said = outcome.errors.stripped
            why = said.isEmpty ? "the helper ended with status \(status)" : said
        case nil: why = outcome.isCut ? "the helper said more than fits" : "timed out after \(Int(seconds)) seconds"
        }
        return Found(pages: pages, cutShort: why.map { "\($0) (\(pages.count) pages read)" })
    }

    /// The pages in what the helper said, a line for each. A last line that was cut is left out.
    static func pages(_ said: Data) throws -> [Int64: String] {
        // At the new line only: the helper leaves other ends of lines as they are inside a page's text.
        let lines = said.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        var pages: [Int64: String] = [:]
        for (n, line) in lines.enumerated() where !line.allSatisfy({ $0 == 0x20 || (0x09...0x0D).contains($0) }) {
            let row: JSONValue
            do {
                row = try JSONReader.read(Data(String(decoding: line, as: UTF8.self).utf8))
            } catch {
                if n == lines.count - 1 { continue }
                throw error
            }
            guard let page = row.object?["page"]?.integer, let text = row.object?["text"]?.string else { throw NotUnderstood() }
            pages[page] = text.stripped
        }
        return pages
    }
}
