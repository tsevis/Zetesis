import Foundation

/// A Markdown report of every book that matches a search, with its best passages and pages.
enum MarkdownExport {
    static let passagesPerBook = 3

    /// Where the library's files are: its first folder and the ones added to it, by their names.
    private struct Places {
        let library: URL
        let folders: [String: String]
    }

    /// Files are linked only when `library` is given: a file to be given away should not say where the books are.
    static func build(outcome: SearchOutcome, hits: [BookHit], titleMatches: [Book], scope: String?,
                      library: URL?, folders: [String: String] = [:],
                      pages: @MainActor (Int64) async throws -> [PageHit]) async throws -> String {
        let places = library.map { Places(library: $0, folders: folders) }
        let date = Date().formatted(date: .numeric, time: .shortened)
        var out = ["# " + String(localized: "Search: \(escape(outcome.text))"), ""]
        var summary = String(localized: "Exported \(date)")
        if let scope { summary += " · \(scope)" }
        let byWords = hits.filter(\.matchesWords)
        let pageTotal = byWords.reduce(0) { $0 + $1.pages }
        summary += " · " + String(localized: "Books with matches: \(byWords.count) · matching pages: \(pageTotal)")
        if byWords.count < hits.count {
            summary += " · " + String(localized: "Found by meaning only: \(hits.count - byWords.count)")
        }
        summary += " · " + String(localized: "Matching title, author or topic: \(titleMatches.count)")
        out += [summary, ""]
        if !titleMatches.isEmpty {
            out += ["## " + String(localized: "Titles, authors, topics"), ""]
            out += titleMatches.map { titleLine($0, places: places) }
            out.append("")
        }
        if !hits.isEmpty {
            out += ["## " + String(localized: "Inside the texts"), ""]
            for (n, hit) in hits.enumerated() {
                try Task.checkCancellation()
                out += section(n + 1, hit: hit, pages: try await pages(hit.book.id), places: places)
            }
        }
        return out.joined(separator: "\n")
    }

    static func suggestedName(for text: String, as format: String = "md") -> String {
        let safe = text.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return String(localized: "Search - \(String(safe.prefix(60)))") + ".\(format)"
    }

    private static func titleLine(_ book: Book, places: Places?) -> String {
        let target = book.mainFile ?? book.folder ?? ""
        let author = book.author.isEmpty ? "" : " — \(escape(book.author))"
        let title = places.map { "[\(escape(book.title))](\(fileURL(target, places: $0)))" } ?? escape(book.title)
        return "- \(title)\(author) · *\(escape(Topic.displayName(book.topic)))*"
    }

    private static func section(_ n: Int, hit: BookHit, pages: [PageHit], places: Places?) -> [String] {
        let book = hit.book
        var lines = ["### \(n). \(escape(book.title))", ""]
        var meta: [String] = []
        if !book.author.isEmpty { meta.append("**\(String(localized: "Author")):** \(escape(book.author))") }
        meta.append("**\(String(localized: "Topic")):** \(escape(Topic.displayName(book.topic)))"
                    + (book.autoTopic ? " (\(String(localized: "automatic")))" : ""))
        if !book.tags.isEmpty { meta.append("**\(String(localized: "Tags")):** \(escape(book.tags.joined(separator: ", ")))") }
        let counted = hit.matchesWords ? String(localized: "Pages with matches") : String(localized: "Nearest pages by meaning")
        meta.append("**\(counted):** \(hit.pages)")
        lines += [meta.joined(separator: " · "), ""]
        if let places { lines += files(of: book, places: places) }
        for page in pages {
            lines.append("- \(place(of: page, in: book, places: places)): \(passage(page.snippet))")
        }
        return lines + [""]
    }

    private static func files(of book: Book, places: Places) -> [String] {
        var files = book.files.map { "[\(($0 as NSString).pathExtension.uppercased())](\(fileURL($0, places: places)))" }
        if let folder = book.folder { files.append("[\(String(localized: "md/images folder"))](\(fileURL(folder, places: places)))") }
        return files.isEmpty ? [] : [String(localized: "Files:") + " " + files.joined(separator: " · "), ""]
    }

    private static func place(of page: PageHit, in book: Book, places: Places?) -> String {
        guard page.isPDFPage, let pdf = book.mainPDF else { return "§\(page.page)" }
        let name = String(localized: "p. \(page.page)")
        return places.map { "[\(name)](\(fileURL(pdf, places: $0, page: page.page)))" } ?? name
    }

    private static func passage(_ snippet: Snippet) -> String {
        snippet.parts.map { part in
            let text = escape(part.text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression))
            return part.isMatch ? "**\(text)**" : text
        }.joined()
    }

    private static func escape(_ text: String) -> String {
        var out = ""
        for ch in text {
            if "\\`*_[]<>#|".contains(ch) { out.append("\\") }
            out.append(ch)
        }
        return out
    }

    private static func fileURL(_ relative: String, places: Places, page: Int? = nil) -> String {
        // Parentheses end a Markdown link target, and file names often have them ("Title (Author).pdf").
        let url = FolderNames.url(relative, in: places.library, folders: places.folders).absoluteString
            .replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
        return page.map { "\(url)#page=\($0)" } ?? url
    }
}
