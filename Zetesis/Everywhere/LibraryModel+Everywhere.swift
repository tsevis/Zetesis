import AppKit

/// The library for the rest of the Mac: Spotlight, Shortcuts, the Services menu.
extension LibraryModel {
    /// The one of this app, for what macOS asks without a window.
    static weak var current: LibraryModel?
    private static let patience = Duration.seconds(10), step = Duration.milliseconds(100)

    /// `present`: also those behind the password, which are told apart so that Spotlight forgets them.
    func tellSpotlight(_ present: [Book], hidden: Set<Int64>) {
        guard let library else { return }
        guard privacy.isReadable else { return spotlight.forgetAll() }
        let counted = noteDesk.counted
        let noted = present.filter { counted.contains($0.key) && !hidden.contains($0.id) }.compactMap { book in
            book.mainPDF.map { (book.key, LibraryLocation.url($0, in: library)) }
        }
        spotlight.show(.init(books: present, hidden: hidden, noted: Dictionary(noted) { first, _ in first }, library: library.path(percentEncoded: false)))
    }

    /// After notes were written in a book.
    func tellSpotlightAgain() {
        let present = Array(booksByID.values) + lockedBooks
        if hasReadBooks { tellSpotlight(present, hidden: secretIDs) }
    }

    struct NotReady: Error, CustomLocalizedStringResourceConvertible {
        let localizedStringResource: LocalizedStringResource = "Zetesis has not read your library yet."
    }

    /// What another program may learn: never a private book, not even while they are open. macOS may have just started the app.
    func booksForOthers() async throws -> [Book] {
        let deadline = ContinuousClock.now + Self.patience
        while !hasReadBooks, .now < deadline { try await Task.sleep(for: Self.step) }
        guard hasReadBooks, privacy.isReadable else { throw NotReady() }
        return booksByTitle.filter { !privateIDs.contains($0.id) }
    }

    /// An address of Zetesis that was opened, by whatever program. False when it has nothing to show.
    func open(address: URL) -> Bool {
        if let words = Sibling.searched(address) {
            uncover()
            searchText = words
        } else if let request = Sibling.Asked(address) {
            show(request)
        } else {
            if let wish = Sibling.Wanted(address) { grant(wish) }
            return false
        }
        return true
    }
}

/// Opens an address in this very app, which brings its window forward, or a new one where it was closed.
enum OwnAddress {
    @MainActor static func open(_ address: URL) {
        NSWorkspace.shared.open([address], withApplicationAt: Bundle.main.bundleURL, configuration: NSWorkspace.OpenConfiguration())
    }

    @MainActor static func copy(_ book: Book, page: Int? = nil) {
        guard let address = Sibling.address(of: book, page: page) else { return }
        HandedOut.write(address, to: .general)
    }
}
