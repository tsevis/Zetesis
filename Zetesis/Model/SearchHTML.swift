import Foundation

/// The search as one web page that needs nothing else: no script, no picture, no address outside it.
extension SearchRecord {
    var html: String {
        """
        <!DOCTYPE html>
        <html lang="\(Locale.current.language.languageCode?.identifier ?? "en")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="generator" content="Zetesis">
        <title>\(Self.escaped(search))</title>
        <style>\(Self.style)</style>
        </head>
        <body>
        <main>
        <h1>\(Self.escaped(search))</h1>
        <p class="quiet">Zetesis · \(Self.escaped(summary))</p>
        \(books.map(Self.section).joined(separator: "\n"))
        </main>
        </body>
        </html>

        """
    }

    private static func section(_ book: Found) -> String {
        let passages = book.passages.map { passage in
            let text = passage.parts.map { $0.isMatch ? "<mark>\(escaped($0.text))</mark>" : escaped($0.text) }.joined()
            return "<p><b>\(escaped(passage.label))</b> \(text)</p>"
        }
        return "<section>\n<h2>\(escaped(book.title))</h2>\n<p class=\"quiet\">\(escaped(book.line))</p>\n\(passages.joined(separator: "\n"))\n</section>"
    }

    static func escaped(_ text: String) -> String {
        [("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    private static let style = """

        :root { color-scheme: light dark; --ink: #2b2521; --quiet: #75685f; --accent: #a64820; --mark: #a6482026; --paper: #fdfbf8; }
        @media (prefers-color-scheme: dark) { :root { --ink: #ece6e0; --quiet: #ab9f95; --accent: #f0a27c; --mark: #f0a27c33; --paper: #1d1917; } }
        body { margin: 0; background: var(--paper); color: var(--ink); font: 1.0625rem/1.6 ui-serif, "New York", Georgia, serif; }
        main { max-width: 42rem; margin: 0 auto; padding: 3.5rem 1.25rem; overflow-wrap: break-word; }
        h1 { font-size: 2rem; line-height: 1.2; margin: 0 0 .5rem; text-wrap: balance; }
        h2 { font-size: 1.2rem; line-height: 1.3; margin: 0; }
        section { margin-top: 2.25rem; }
        section p { margin: .5rem 0 0; }
        .quiet { color: var(--quiet); font-size: .9rem; }
        b { color: var(--accent); }
        mark { background: var(--mark); color: inherit; border-radius: .2em; padding: 0 .15em; }
        @media print { :root { --ink: #000; --quiet: #444; --paper: #fff; } main { max-width: none; padding: 0; } section { break-inside: avoid; } }

        """
}
