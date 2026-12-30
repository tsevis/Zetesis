import SwiftUI

/// Who wrote a book: a click on a name brings all of that person's books. Names that say nobody are plain words.
struct AuthorLine: View {
    @Environment(LibraryModel.self) private var model
    let author: String
    private static let scheme = "zetesis-author:"

    var body: some View {
        let people = Bonds.people(in: author)
        if people.isEmpty {
            Text(author).foregroundStyle(.secondary)
        } else {
            Text(names(people))
                .foregroundStyle(.secondary)
                .tint(.secondary)
                .environment(\.openURL, OpenURLAction { url in
                    guard let key = Self.key(in: url) else { return .systemAction }
                    model.showBooks(by: key)
                    return .handled
                })
                .help("Show all the books by this author")
        }
    }

    /// One person as the book has the name, dates and all; several one after the other.
    private func names(_ people: [Bonds.Person]) -> AttributedString {
        let links = people.map { person in
            var name = AttributedString(people.count == 1 ? author : person.name)
            name.link = Self.address(of: person.key)
            return name
        }
        return links.dropFirst().reduce(links[0]) { $0 + AttributedString("; ") + $1 }
    }

    private static func address(of key: String) -> URL? {
        key.addingPercentEncoding(withAllowedCharacters: .alphanumerics).flatMap { URL(string: scheme + $0) }
    }

    private static func key(in url: URL) -> String? {
        guard url.absoluteString.hasPrefix(scheme) else { return nil }
        return String(url.absoluteString.dropFirst(scheme.count)).removingPercentEncoding
    }
}

/// For the menu of a book: the other books of those who wrote it.
struct AuthorButtons: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        ForEach(Bonds.people(in: book.author), id: \.key) { person in
            Button("All Books by \(person.name)") { model.showBooks(by: person.key) }
        }
    }
}
