import Foundation

/// The Internet Archive: old books whose rights have ended, scanned and free.
enum InternetArchive {
    private struct Answer: Decodable {
        struct Response: Decodable { let docs: [Readable<Item>] }
        let response: Response
    }

    private struct Item: Decodable {
        let identifier: String
        let title: Texts
        let creator: Texts?
        let year: Texts?
        let subject: Texts?
    }

    /// The archive gives one text, several, or a number, for the same field.
    private struct Texts: Decodable {
        let all: [String]

        init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let text = try? value.decode(String.self) { all = [text] }
            else if let number = try? value.decode(Int.self) { all = [String(number)] }
            else { all = try value.decode([String].self) }
        }
    }

    private struct Files: Decodable { let result: [File] }

    struct File: Decodable, Equatable, Sendable {
        let name: String
        let format: String?
        let size: String?

        var bytes: Int64? { size.flatMap(Int64.init) }
    }

    private static let host = "archive.org"
    private static let limit = 600
    private static let oldest = 1500
    /// Rights end 95 years after a book came out, at the end of that year.
    private static let yearsOfRights = 95
    /// Only what libraries scanned: what people put there by themselves says of new books that they are old.
    private static let ownScans = " AND NOT collection:(inlibrary OR printdisabled OR internetarchivebooks OR opensource OR folkscanomy)"

    /// The latest year whose books are free, where the archive is.
    static func latestFreeYear(on date: Date) -> Int { Calendar(identifier: .gregorian).component(.year, from: date) - yearsOfRights - 1 }

    /// One question for each word: together, a word of many meanings would fill the answer with what it alone finds.
    static func questions(about words: [String], on date: Date) -> [URL] { words.compactMap { search(about: $0, on: date) } }

    private static func search(about word: String, on date: Date) -> URL? {
        let any = TopicWords.forms(of: word).map { "\"\($0.quoted)\"" }.joined(separator: " OR ")
        return search("(title:(\(any)) OR subject:(\(any))) AND mediatype:texts AND year:[\(oldest) TO \(latestFreeYear(on: date))]"
            + ownScans)
    }

    /// Where one of these books, by title and author, is free.
    static func search(for books: [WindowBook], on date: Date) -> URL? {
        guard !books.isEmpty else { return nil }
        let any = books.map { "(title:(\"\($0.mainTitle.inWords)\") AND creator:(\"\($0.surname.inWords)\"))" }.joined(separator: " OR ")
        return search("(\(any)) AND mediatype:texts AND year:[\(oldest) TO \(latestFreeYear(on: date))]"
            + ownScans)
    }

    private static func search(_ query: String) -> URL? {
        var address = URLComponents(string: "https://\(host)/advancedsearch.php")
        address?.queryItems = [URLQueryItem(name: "q", value: query)]
            + ["identifier", "title", "creator", "year", "subject"].map { URLQueryItem(name: "fl[]", value: $0) }
            + [("sort[]", "downloads desc"), ("rows", "\(limit)"), ("output", "json")].map { URLQueryItem(name: $0.0, value: $0.1) }
        return address?.url
    }

    /// The scans of an answer that have an author.
    static func books(in answer: Data) throws -> [Candidate] {
        try JSONDecoder().decode(Answer.self, from: answer).response.docs.compactMap(\.value).compactMap { item in
            let title = tidy(item.title.all.first ?? ""), author = author(item.creator?.all.first ?? "")
            guard isIdentifier(item.identifier), !title.isEmpty, !author.isEmpty else { return nil }
            let book = WindowBook(id: item.identifier, title: title, author: author, year: item.year?.all.first ?? "", scan: item.identifier)
            return Candidate(book: book, subjects: item.subject?.all ?? [])
        }
    }

    static func page(_ identifier: String) -> URL? { address("details", identifier) }
    static func cover(_ identifier: String) -> URL? { address("services/img", identifier) }
    static func files(_ identifier: String) -> URL? { address("metadata", identifier + "/files") }
    static func file(_ file: File, of identifier: String) -> URL? { address("download", identifier + "/" + file.name) }

    /// The PDF to take: one with its text, so that it can be searched at once, before one of pictures only.
    static func pdf(in answer: Data) throws -> File? {
        let all = try JSONDecoder().decode(Files.self, from: answer).result.filter { $0.name.lowercased().hasSuffix(".pdf") && !$0.name.contains("..") }
        return all.first { $0.format == "Text PDF" } ?? all.first { $0.name.hasSuffix("_text.pdf") } ?? all.first { $0.format?.contains("PDF") == true }
    }

    /// Whether an address, also one the archive sends us on to, is the archive's own.
    static func isOwn(_ address: URL) -> Bool {
        address.isSafe(on: [host])
    }

    private static func isIdentifier(_ text: String) -> Bool {
        !text.isEmpty && !text.hasPrefix(".") && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }
    }

    private static func address(_ place: String, _ path: String) -> URL? {
        var address = URLComponents()
        (address.scheme, address.host, address.path) = ("https", host, "/\(place)/\(path)")
        return address.url
    }

    /// "Scheible, J. (Johann), 1789-1866" without what stands in brackets and the years.
    private static func author(_ text: String) -> String {
        text.replacing(/\s*[(\[][^)\]]*[)\]]/, with: "").replacing(/,?\s*(b\.\s*|d\.\s*|ca\.\s*)?\d{4}\??\s*-?\s*(\d{4})?.*$/, with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    private static func tidy(_ title: String) -> String {
        title.replacing(/\s*\[(microform|electronic resource)\]/, with: "").replacing(/[\[\]]/, with: "").replacing(" : ", with: ": ").trimmingCharacters(in: .whitespaces.union(["."]))
    }
}

extension URL {
    /// Encrypted, and on one of the hosts or under it. An escaped host is no honest host.
    func isSafe(on hosts: [String]) -> Bool {
        guard scheme == "https", let host = host(percentEncoded: true)?.lowercased(), !host.contains("%") else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

extension WindowBook {
    /// "Barlow, The history and principles of weaving (1879).pdf": the library reads author and title from it.
    var fileName: String { PDFName.of(surname: surname, title: mainTitle, year: year) }
}

/// The name of a file that came from the internet.
enum PDFName {
    /// In bytes, as the disk counts them; it takes 255 with what else a name is given.
    private static let longest = 200

    static func of(surname: String, title: String, year: String) -> String {
        let name = [surname, title].filter { !$0.isEmpty }.joined(separator: ", ") + (year.isEmpty ? "" : " (\(year))")
        let safe = name.map { "/:\\\0\n\r\t".contains($0) ? " " : $0 }.reduce(into: "") { $0.append($1) }
        var short = safe.trimmingCharacters(in: .whitespaces.union(["."]))
        while short.utf8.count > longest { short.removeLast() }
        return short + ".pdf"
    }
}
