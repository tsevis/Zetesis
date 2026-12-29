import Foundation

/// What Zetesis and AnaZetesis say to each other: addresses that one opens in the other, and the list of books that
/// AnaZetesis keeps of its researches. An address only shows a book of the index, since any program can open one.
enum Sibling {
    static let longestQuestion = 2000

    /// A book AnaZetesis asks to see.
    struct Asked: Equatable, Sendable {
        let title: String, author: String
        /// As AnaZetesis knows it. It is compared with the index, never opened.
        let file: String?
        let page: Int?

        init?(_ url: URL) {
            guard url.scheme == "zetesis", url.host() == "book",
                  let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 } }
            guard let title = value("title") else { return nil }
            self.title = title
            author = value("author") ?? ""
            file = value("file")
            page = value("page").flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
        }

        func find(in books: some Collection<Book>, library: URL, folders: [String: String] = [:]) -> Book? {
            books.first { Sibling.isSame($0, title: nil, author: nil, file: file, library: library, folders: folders) }
                ?? books.first { Sibling.isSame($0, title: title, author: author, file: nil, library: library, folders: folders) }
        }
    }

    static func ask(_ question: String) -> URL? {
        address("ask", "q", String(question.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestQuestion)))
    }

    static func research(_ folder: String) -> URL? { address("research", "folder", folder) }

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
