import Foundation

/// What Zetesis and AnaZetesis say to each other: addresses that one opens in the other, and the list of books that
/// AnaZetesis keeps of its researches. Any program can open an address: it only shows a book of the index, or puts on the
/// list of the wanted a work that the library's own report has.
enum Sibling {
    static let longestQuestion = 2000

    /// Of all the copies on this Mac, the one that is installed: macOS may prefer one that was only built or put aside.
    static func installed(among copies: [URL], folders: [URL] = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])) -> URL? {
        folders.lazy.compactMap { folder in copies.first { $0.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path + "/") } }.first ?? copies.first
    }

    /// A book AnaZetesis asks to see.
    struct Asked: Equatable, Sendable {
        let title: String, author: String
        /// As AnaZetesis knows it. It is compared with the index, never opened.
        let file: String?
        /// As the index does; only in an address of our own.
        let key: String?
        let page: Int?

        /// It may come from any page of the internet.
        var shownTitle: String { Sibling.oneLine(title) ?? "" }

        /// A book that Spotlight has.
        init(key: String) { (title, author, file, self.key, page) = ((key as NSString).lastPathComponent, "", nil, key, nil) }

        init?(_ url: URL) {
            guard url.scheme == "zetesis", url.host() == "book",
                  let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 } }
            guard let title = value("title") else { return nil }
            self.title = title
            author = value("author") ?? ""
            file = value("file")
            key = value("key")
            page = value("page").flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
        }

        func find(in books: some Collection<Book>, library: URL, folders: [String: String] = [:]) -> Book? {
            key.flatMap { key in books.first { $0.key == key } }
                ?? books.first { Sibling.isSame($0, title: nil, author: nil, file: file, library: library, folders: folders) }
                ?? books.first { Sibling.isSame($0, title: title, author: author, file: nil, library: library, folders: folders) }
        }
    }

    /// A work that AnaZetesis asks to put on the list of the wanted. It brings no words of its own, only the number of the work.
    struct Wanted: Equatable, Sendable {
        private let library: String, id: String

        init?(_ url: URL) {
            guard url.scheme == "zetesis", url.host() == "want",
                  let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 } }
            guard let library = value("library"), let id = value("id") else { return nil }
            (self.library, self.id) = (library, id)
        }

        func isOf(_ folder: URL) -> Bool {
            func bare(_ path: String) -> String { path.hasSuffix("/") ? String(path.dropLast()) : path }
            return bare(library) == bare(folder.path(percentEncoded: false))
        }

        /// Nil when it is of another library, or the report does not have it.
        func find(in report: LibraryReport, library: URL) -> LibraryReport.MissingBook? { isOf(library) ? report.missing.first { $0.id == id } : nil }
    }

    static func ask(_ question: String) -> URL? {
        address("ask", "q", String(question.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestQuestion)))
    }

    static let mostBooks = 5000

    /// A question for these books alone; `topic` when they are all of one. Nil for none, or for more than AnaZetesis takes.
    static func ask(books ids: [Int64], topic: String? = nil, in library: URL) -> URL? {
        guard !ids.isEmpty, ids.count <= mostBooks else { return nil }
        var parts = URLComponents()
        (parts.scheme, parts.host) = ("anazetesis", "books")
        parts.queryItems = [URLQueryItem(name: "library", value: library.path(percentEncoded: false)), URLQueryItem(name: "ids", value: ids.map(String.init).joined(separator: ","))]
            + (topic.map { [URLQueryItem(name: "topic", value: $0)] } ?? [])
        return parts.url
    }

    static func research(_ folder: String) -> URL? { address("research", "folder", folder) }

    // MARK: - Addresses of our own, which Spotlight, Shortcuts and other programs open

    static let longestSearch = 300

    /// A book, at one of its pages.
    static func address(of book: Book, page: Int? = nil) -> URL? {
        var parts = URLComponents()
        (parts.scheme, parts.host) = ("zetesis", "book")
        parts.queryItems = [("title", book.title), ("author", book.author), ("key", book.key), ("page", page.map(String.init) ?? "")]
            .filter { !$0.1.isEmpty }.map { URLQueryItem(name: $0.0, value: $0.1) }
        return parts.url
    }

    /// A search of the library; nil when there is nothing to look for.
    static func search(_ words: String) -> URL? {
        guard let words = oneLine(words) else { return nil }
        var parts = URLComponents()
        (parts.scheme, parts.host, parts.queryItems) = ("zetesis", "search", [URLQueryItem(name: "q", value: words)])
        return parts.url
    }

    /// What an address asks to search for. It may come from anyone.
    static func searched(_ url: URL) -> String? {
        guard url.scheme == "zetesis", url.host() == "search" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value.flatMap(oneLine)
    }

    fileprivate static func oneLine(_ words: String) -> String? {
        let line = words.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(longestSearch)
        return line.isEmpty ? nil : String(line)
    }

    private static func address(_ host: String, _ name: String, _ value: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = "anazetesis"
        parts.host = host
        parts.queryItems = [URLQueryItem(name: name, value: value)]
        return parts.url
    }

    /// The same file, or, where the file has moved, the same title and author.
    private static func isSame(_ book: Book, title: String?, author: String?, file: String?, library: URL, folders: [String: String]) -> Bool {
        if let file { return (book.files + book.markdown).contains { FolderNames.url($0, in: library, folders: folders).path(percentEncoded: false) == file } }
        guard let title else { return false }
        // The other program has them as the index does.
        return book.title == BookNames.title(title) && book.author == author.map(BookNames.author)
    }

    // MARK: - The researches

    struct Research: Decodable, Equatable, Identifiable, Sendable {
        struct Quoted: Decodable, Equatable, Sendable { let title: String, author: String, file: String? }

        let folder: String, title: String
        let books: [Quoted]
        var id: String { folder }
    }

    private struct List: Decodable { let version: Int, researches: [Research] }

    static let quoted = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/AnaZetesis/quoted.json")

    /// Empty where AnaZetesis was never used, or writes what this version does not know.
    static func researches(in file: URL = quoted) -> [Research] {
        guard let data = try? Data(contentsOf: file), let list = try? JSONDecoder().decode(List.self, from: data), list.version == 1 else { return [] }
        return list.researches
    }

    static func researches(_ all: [Research], quoting book: Book, library: URL, folders: [String: String] = [:]) -> [Research] {
        all.filter { research in
            research.books.contains {
                isSame(book, title: nil, author: nil, file: $0.file, library: library, folders: folders) || isSame(book, title: $0.title, author: $0.author, file: nil, library: library, folders: folders)
            }
        }
    }
}
