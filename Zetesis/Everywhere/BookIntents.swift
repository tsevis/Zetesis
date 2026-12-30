import AppIntents
import Foundation

/// A book of the library, in Shortcuts.
struct BookEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Book")
    static let defaultQuery = BookQuery()

    /// The book's key in the index.
    let id: String
    @Property(title: "Title") var title: String
    @Property(title: "Author") var author: String

    init(_ book: Book) {
        id = book.key
        (title, author) = (book.title, book.author)
    }

    var displayRepresentation: DisplayRepresentation {
        author.isEmpty ? DisplayRepresentation(title: "\(title)") : DisplayRepresentation(title: "\(title)", subtitle: "\(author)")
    }
}

struct BookQuery: EntityStringQuery {
    private static let most = 50
    private static let suggested = 12

    @MainActor private func books() async throws -> [Book] { try await LibraryModel.current?.booksForOthers() ?? [] }

    func entities(for identifiers: [String]) async throws -> [BookEntity] {
        let wanted = Set(identifiers)
        return try await books().filter { wanted.contains($0.key) }.map(BookEntity.init)
    }

    func entities(matching string: String) async throws -> [BookEntity] {
        let words = string.split(whereSeparator: \.isWhitespace)
        return try await books().filter { book in
            let name = book.title + " " + book.author
            return words.allSatisfy { name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }.prefix(Self.most).map(BookEntity.init)
    }

    func suggestedEntities() async throws -> [BookEntity] {
        try await books().sorted { $0.added > $1.added }.prefix(Self.suggested).map(BookEntity.init)
    }
}

struct SearchBooksIntent: AppIntent {
    static let title: LocalizedStringResource = "Search My Books"
    static let description = IntentDescription("Finds the pages of your library that say something.")
    static let openAppWhenRun = true

    @Parameter(title: "Words", requestValueDialog: "What are you looking for?") var words: String

    static var parameterSummary: some ParameterSummary { Summary("Search my books for \(\.$words)") }

    @MainActor func perform() async throws -> some IntentResult {
        guard let address = Sibling.search(words) else { throw $words.needsValueError() }
        OwnAddress.open(address)
        return .result()
    }
}

struct OpenBookIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Book"
    static let description = IntentDescription("Opens a book of your library, at a page if you give one.")
    static let openAppWhenRun = true

    @Parameter(title: "Book") var target: BookEntity
    @Parameter(title: "Page", inclusiveRange: (1, 100_000)) var page: Int?

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$target) at page \(\.$page)") }

    @MainActor func perform() async throws -> some IntentResult {
        guard let book = try await LibraryModel.current?.booksForOthers().first(where: { $0.key == target.id }),
              let address = Sibling.address(of: book, page: page ?? 1) else { throw BookGone() }
        OwnAddress.open(address)
        return .result()
    }

    private struct BookGone: Error, CustomLocalizedStringResourceConvertible {
        let localizedStringResource: LocalizedStringResource = "The book is not in this library."
    }
}

struct NewBooksIntent: AppIntent {
    static let title: LocalizedStringResource = "New Books"
    static let description = IntentDescription("The books that came into your library lately, newest first.")
    private static let day = 86_400.0
    private static let spoken = 3

    @Parameter(title: "Days", default: 7, inclusiveRange: (1, 365)) var days: Int

    static var parameterSummary: some ParameterSummary { Summary("Books of the last \(\.$days) days") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[BookEntity]> & ProvidesDialog {
        let since = Date().addingTimeInterval(-Double(days) * Self.day)
        let books = try await (LibraryModel.current?.booksForOthers() ?? []).filter { $0.added >= since }.sorted { $0.added > $1.added }
        let names = books.prefix(Self.spoken).map(\.title).joined(separator: ", ")
        return .result(value: books.map(BookEntity.init), dialog: books.isEmpty ? "No new books." : "New books: \(books.count). \(names)")
    }
}

/// No phrase names a book: Siri would keep the titles, also of one that is made private later.
struct ZetesisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SearchBooksIntent(), phrases: ["Search my books in \(.applicationName)", "Search \(.applicationName)"],
                    shortTitle: "Search My Books", systemImageName: "magnifyingglass")
        AppShortcut(intent: OpenBookIntent(), phrases: ["Open a book in \(.applicationName)"],
                    shortTitle: "Open Book", systemImageName: "book")
        AppShortcut(intent: NewBooksIntent(), phrases: ["What is new in \(.applicationName)"],
                    shortTitle: "New Books", systemImageName: "sparkles")
    }
}
