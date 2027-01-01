import Foundation
import Quartz

/// The private collection: its books are nowhere in the app until the password is given.
extension LibraryModel {
    /// Puts books in, asking for a password first where there is none. When it is locked they are gone from the shelves at once.
    /// It cannot be undone with ⌘Z, which would bring a book out without the password.
    func makePrivate(_ books: [Book]) {
        guard privacy.hasPassword else { return privacy.request = .make(books) }
        guard let library else { return }
        keepPrivate(privacy.collection.adding(books, in: Self.id(of: library)))
        markPrivate()
    }

    func takeOutOfPrivate(_ books: [Book]) {
        guard privacy.isOpen, let library else { return }
        keepPrivate(privacy.collection.removing(books, among: allBooks, in: Self.id(of: library)))
    }

    func isPrivate(_ books: [Book]) -> Bool { !books.isEmpty && books.allSatisfy { privateIDs.contains($0.id) } }

    /// The books of the collection, once the password is given; asks for it otherwise.
    func showPrivate() {
        guard privacy.isOpen else { return privacy.request = privacy.hasPassword ? .open : .make([]) }
        (settingsPage, guide.isShown, searchText) = (nil, false, "")
        // Of an empty collection there is no shelf.
        if !privateIDs.isEmpty { go(to: .privateBooks) }
    }

    /// The right password was given: the books stand on their shelves again.
    func openPrivate() {
        privacy.open()
        reshelve()
        showPrivate()
    }

    /// A book behind the password, also when it is a copy that was set aside.
    func isLocked(_ book: Int64) -> Bool { !privacy.isOpen && secretIDs.contains(book) }

    /// Also those that are not shown: the private ones, and the copies that were set aside.
    var allBooks: [Book] { asideBooks + lockedBooks + booksByID.values }

    /// What the internet may be asked about: never a private book, not even while they are open, and none when it is not
    /// known which are.
    var booksForTheInternet: [Book] {
        hasReadBooks && privacy.isReadable ? allBooks.filter { !secretIDs.contains($0.id) } : []
    }

    static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }

    func lockPrivate() {
        // A new password that was being set, by someone who has left.
        privacy.request = nil
        guard privacy.isOpen else { return }
        // Whatever was typed may have been about them.
        searchText = ""
        privacy.lock()
        if QLPreviewPanel.sharedPreviewPanelExists() { QLPreviewPanel.shared().orderOut(nil) }
        reshelve()
        galaxy.clear()
        table.clear()
        if shelf == .privateBooks { go(to: .all) }
    }

    private func keepPrivate(_ collection: PrivateCollection) {
        privacy.keep(collection)
        reshelve()
        // A question that is on its way may name a book that has just become private.
        catalogue.stop()
        shoots.stopLooking()
        askLibrarians()
        if shelf == .privateBooks, privateIDs.isEmpty { go(to: .all) }
    }

    // MARK: Files that move

    struct Followed: Sendable { let found: [Int64: [FileMark]], state: String? }

    /// Private books of the index that were moved or renamed, by what their files hold. Nil when there is nothing new to
    /// look for. The disk is read before the books are shown, or they would be on the shelves for a moment.
    func followPrivate(among books: [Book], in library: URL) async -> Followed? {
        let trail = privateTrail(in: library), id = Self.id(of: library), looked = privacy.vault.looked
        let followed = await Task.detached(priority: .userInitiated) { () -> Followed? in
            guard let state = trail.state(of: books, in: id), state != looked else { return nil }
            let found = trail.found(among: books)
            // Of a disk that is away nothing can be said: it is looked at another time.
            return Followed(found: found.books, state: found.isWhole ? state : nil)
        }.value
        // A book was put in or taken out meanwhile: what was found may be of one that is out.
        return trail.collection == privacy.collection ? followed : await followPrivate(among: books, in: library)
    }

    func keepFollowed(_ followed: Followed?, among books: [Book], in library: URL) {
        privacy.keep(privacy.collection.following(books, in: Self.id(of: library), found: followed?.found ?? [:]), looked: followed?.state)
    }

    /// Notes what the files of the private books hold now, to know them when they are somewhere else.
    func markPrivate() {
        guard let library else { return }
        let books = allBooks, secret = books.filter { secretIDs.contains($0.id) }, trail = privateTrail(in: library)
        guard !secret.isEmpty else { return }
        Task {
            let (marks, found) = await Task.detached(priority: .utility) {
                let marks = trail.marks(of: secret)
                return (marks, trail.replaced(by: marks, among: books))
            }.value
            guard library == self.library else { return }
            guard trail.collection == privacy.collection else { return markPrivate() }
            // Until the disk is back it is not known whether the file was changed, or another took its place.
            guard found.isWhole else { return }
            privacy.keep(trail.collection.following(books, in: Self.id(of: library), found: found.books).marked(marks, in: Self.id(of: library)))
            if !found.books.isEmpty { reshelve() }
        }
    }

    private func privateTrail(in library: URL) -> PrivateTrail {
        let folders = LibraryFolders.load(for: library)
        return PrivateTrail(collection: privacy.collection) { FolderNames.url($0, in: library, folders: folders) }
    }
}
