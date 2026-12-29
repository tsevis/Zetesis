import Foundation

/// Where a book can be looked for: on the web, or in shops and libraries. Nothing is sent before the person opens the link, in their own browser.
enum Bookshop: String, CaseIterable, Identifiable, Sendable {
    case google, googleBooks, archive, openLibrary, abebooks, bookfinder, worldcat, politeia

    /// To read of it, and where it may be read or borrowed on the screen.
    static let web: [Bookshop] = [.google, .googleBooks, .archive, .openLibrary]
    /// To buy it, or to find it on a shelf.
    static let shops: [Bookshop] = [.abebooks, .bookfinder, .worldcat, .politeia]

    var id: String { rawValue }

    var name: String {
        switch self {
        case .google: "Google"
        case .googleBooks: "Google Books"
        case .archive: "Internet Archive"
        case .openLibrary: "Open Library"
        case .abebooks: "AbeBooks"
        case .bookfinder: "BookFinder"
        case .worldcat: "WorldCat"
        case .politeia: "Πολιτεία"
        }
    }

    func address(of book: WindowBook) -> URL? {
        let both = "\(book.mainTitle) \(book.surname)"
        let (page, fields): (String, [(String, String)]) = switch self {
        case .google: ("https://www.google.com/search", [("q", "\"\(book.mainTitle)\" \(book.surname)")])
        case .googleBooks: ("https://www.google.com/search", [("tbm", "bks"), ("q", both)])
        case .archive: ("https://archive.org/search", [("query", both)])
        case .openLibrary: ("https://openlibrary.org/search", [("title", book.mainTitle), ("author", book.surname)])
        case .abebooks: ("https://www.abebooks.com/servlet/SearchResults", [("an", book.surname), ("tn", book.mainTitle)])
        case .bookfinder: ("https://www.bookfinder.com/search/", [("author", book.surname), ("title", book.mainTitle), ("lang", "en"),
                                                                  ("mode", "basic"), ("st", "sr"), ("ac", "qr")])
        case .worldcat: ("https://search.worldcat.org/search", [("q", both)])
        case .politeia: ("https://www.politeianet.gr/el/search-results", [("query", both)])
        }
        var address = URLComponents(string: page)
        address?.queryItems = fields.map { URLQueryItem(name: $0.0, value: $0.1) }
        return address?.url
    }
}
