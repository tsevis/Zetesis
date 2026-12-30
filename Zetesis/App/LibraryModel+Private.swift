import Foundation
import Quartz

/// The private collection: its books are nowhere in the app until the password is given.
extension LibraryModel {
    /// Puts books in, asking for a password first where there is none. When it is locked they are gone from the shelves at once.
    /// It cannot be undone with ⌘Z, which would bring a book out without the password.
    func makePrivate(_ books: [Book]) {
        guard privacy.hasPassword else { return privacy.request = .make(books) }
        keepPrivate(privacy.collection.adding(books))
    }

    func takeOutOfPrivate(_ books: [Book]) {
        guard privacy.isOpen else { return }
        keepPrivate(privacy.collection.removing(books))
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
    func isLocked(_ book: Int64) -> Bool {
        !privacy.isOpen && (lockedBooks.contains { $0.id == book } || privacy.collection.ids(among: asideBooks).contains(book))
    }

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
        if shelf == .privateBooks, privateIDs.isEmpty { go(to: .all) }
    }
}
