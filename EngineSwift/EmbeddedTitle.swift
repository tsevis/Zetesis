import Foundation

/// A title, an author and subjects as a book itself gives them (Engine/metadata.py), for books whose file name does
/// not. Titles are often left over from the program that made the file ("untitled"), so those are ignored.
struct EmbeddedTitle {
    var title = "", author = "", subjects: [String] = []

    private static let minTitle = 3
    /// An OPF this large is a zip bomb, not a package document.
    private static let maxPackage = 5_000_000
    private static let infoSeconds = 30.0
    private static let container = "META-INF/container.xml"

    /// Not a placeholder, and at least one pronounceable word (codes like "g1_prnt" or "RSGJ_A" have none).
    static func isReal(_ title: String) -> Bool {
        let vowels = Set("aeiouy".unicodeScalars)
        let hasWord = title.longWords.contains { word in
            word.caseless.unicodeScalars.contains(where: vowels.contains) || !word.utf8.allSatisfy { $0 < 0x80 }
        }
        return title.codePoints >= minTitle && hasWord && !isPlaceholder(title)
    }

    private static func isPlaceholder(_ title: String) -> Bool {
        let title = title.caseless
        if ["untitled", "unknown", "title", "print"].contains(title) { return true }
        if ["microsoft word", "microsoft powerpoint", "c:\\", "/"].contains(where: { title.begins(with: $0) }) { return true }
        if [".doc", ".docx", ".indd", ".qxd", ".pdf", ".tex", ".dvi", ".ps", ".rtf", ".odt"].contains(where: { title.ends(with: $0) }) { return true }
        func rest(after start: String, _ isGood: (Unicode.Scalar) -> Bool) -> Bool {
            title.begins(with: start) && title.unicodeScalars.dropFirst(start.unicodeScalars.count).allSatisfy(isGood)
        }
        return ["document", "doc", "book", ""].contains { rest(after: $0, \.isDecimal) } || rest(after: "scan", \.isWord)
            || (title != "layout " && rest(after: "layout ", \.isDecimal))
    }

    private static func realAuthor(_ author: String) -> String {
        let isNobody = ["my pc", "user", "admin", "administrator", "owner", "unknown", "author"].contains(author.caseless)
        return isNobody || !author.unicodeScalars.contains(where: \.isWord) ? "" : author
    }

    /// The first usable title among a book's files, Calibre's package beside them first.
    static func read(_ files: [PosixPath], home: EngineHome) -> EmbeddedTitle? {
        for file in files {
            let calibre = file.parent / "metadata.opf"
            guard calibre.isFile, home.folders.holds(calibre), let size = calibre.size, size <= maxPackage else { continue }
            if let found = real(try? package(calibre.contents())) { return found }
        }
        // A damaged book must never stop the update: the next file is tried.
        for file in files {
            let found = switch file.kind {
            case ".epub": try? inEPUB(file)
            case ".pdf": try? inPDF(file, home: home)
            default: nil as EmbeddedTitle?
            }
            if let found = real(found) { return found }
        }
        return nil
    }

    private static func real(_ found: EmbeddedTitle?) -> EmbeddedTitle? { found.flatMap { isReal($0.title) ? $0 : nil } }

    private static func package(_ data: Data) throws -> EmbeddedTitle? {
        guard let elements = XMLElements.read(data) else { return nil }
        func texts(_ name: String) -> [String] {
            elements.filter { $0.space == "http://purl.org/dc/elements/1.1/" && $0.name == name }.map(\.text.cleaned).filter { !$0.isEmpty }
        }
        return EmbeddedTitle(title: texts("title").first ?? "", author: texts("creator").joined(separator: ", "), subjects: texts("subject"))
    }

    private static func inEPUB(_ file: PosixPath) throws -> EmbeddedTitle? {
        let zip = try ZipArchive(file)
        func small(_ entry: ZipArchive.Entry?) throws -> Data? {
            guard let entry, entry.size <= maxPackage else { return nil }
            return try zip.read(entry, limit: maxPackage)
        }
        let named = try small(zip.entry(named: container)).flatMap(XMLElements.read)?
            .first { $0.name.ends(with: "rootfile") && !($0.attributes["full-path"] ?? "").isEmpty }?.attributes["full-path"]
        let entry = if let named { zip.entry(named: named) } else {
            zip.entries.first { $0.name.pythonLowercased.ends(with: ".opf") }.flatMap { zip.entry(named: $0.name) }
        }
        return try small(entry).flatMap(package)
    }

    private static func inPDF(_ file: PosixPath, home: EngineHome) throws -> EmbeddedTitle {
        let said = try PDFTools(home: home).run("pdfinfo", ["-enc", "UTF-8", file.text], appFlag: "--info", file, seconds: infoSeconds)
        var fields: [String: String] = [:]
        for line in said.lines {
            guard let colon = line.utf8.firstIndex(of: UInt8(ascii: ":")) else { continue }
            fields[String(line[..<colon])] = String(line[line.utf8.index(after: colon)...]).cleaned
        }
        let title = fields["Title"] ?? ""
        return EmbeddedTitle(title: isReal(title) ? title : "", author: realAuthor(fields["Author"] ?? ""))
    }
}

/// The elements of an XML document in their order, each with the text before its first child. Nil when it is not XML.
private final class XMLElements: NSObject, XMLParserDelegate {
    struct Element {
        let space: String, name: String, attributes: [String: String]
        var text = "", hasChild = false
    }

    private var elements: [Element] = [], open: [Int] = []

    static func read(_ data: Data) -> [Element]? {
        let reader = XMLElements(), parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        return parser.parse() ? reader.elements : nil
    }

    /// No package needs names of its own for text, and a few kilobytes of them can unfold to gigabytes.
    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName: String, value: String?) { parser.abortParsing() }

    func parser(_: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        if let parent = open.last { elements[parent].hasChild = true }
        open.append(elements.count)
        elements.append(Element(space: namespaceURI ?? "", name: name, attributes: attributes))
    }

    func parser(_: XMLParser, didEndElement: String, namespaceURI: String?, qualifiedName: String?) { open.removeLast() }

    func parser(_: XMLParser, foundCharacters text: String) { add(text) }

    func parser(_: XMLParser, foundCDATA data: Data) { add(String(decoding: data, as: UTF8.self)) }

    private func add(_ text: String) {
        if let last = open.last, !elements[last].hasChild { elements[last].text += text }
    }
}
