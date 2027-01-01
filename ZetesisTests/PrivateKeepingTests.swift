import Foundation
import Testing

/// The private collection against real files and real settings, both made for the test.
final class PrivateKeepingTests {
    private let folder: URL, suite = "zetesis-test-\(UUID().uuidString)"
    private let settings: UserDefaults, store: PrivateStore

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: suite, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        settings = try #require(UserDefaults(suiteName: suite))
        store = PrivateStore(settings: settings, spare: folder.appending(path: "support/private.json"))
    }

    deinit {
        settings.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    private var library: String { folder.path(percentEncoded: false) }

    private func book(_ id: Int64, _ name: String, by author: String = "", holding text: String? = nil) throws -> Book {
        if let text { try Data(text.utf8).write(to: folder.appending(path: name + ".pdf")) }
        return Book(id: id, key: name, title: name, author: author, topic: "Art", tags: [], autoTopic: false, files: [name + ".pdf"],
                    markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    private func trail(_ collection: PrivateCollection) -> PrivateTrail {
        PrivateTrail(collection: collection) { [folder] in folder.appending(path: $0) }
    }

    /// The collection once a book is in it and its files have been looked at.
    private func keeping(_ book: Book) -> PrivateCollection {
        let added = PrivateCollection().adding([book], in: library)
        return added.marked(trail(added).marks(of: [book]), in: library)
    }

    /// Catches a private book that is back on the shelves because its file got another name, which is its title too; one that
    /// is hidden in its place; and one that cannot be taken out again.
    @Test func aRenamedBookStaysPrivateUntilItIsTakenOut() throws {
        let before = keeping(try book(1, "Justine", by: "Sade", holding: "a text"))
        try FileManager.default.removeItem(at: folder.appending(path: "Justine.pdf"))
        let now = [try book(2, "Scan 7", holding: "a text"), try book(3, "Scan 8", holding: "b text")]
        let after = before.following(now, in: library, found: trail(before).found(among: now).books)
        #expect(after.ids(among: now, in: library) == [2])
        let out = after.removing([now[0]], among: now, in: library)
        #expect(out.following(now, in: library, found: trail(out).found(among: now).books).ids(among: now, in: library).isEmpty)
    }

    /// Catches a private book that is shown because a new file took its place after it was renamed: its place is not empty.
    @Test func aBookWhosePlaceWasTakenStaysPrivate() throws {
        let before = keeping(try book(1, "Scan", holding: "a text"))
        let now = [try book(1, "Scan", holding: "another text"), try book(2, "Diary", holding: "a text"), try book(3, "Third", holding: "c text")]
        let look = trail(before), marks = look.marks(of: [now[0]])
        let after = before.following(now, in: library, found: look.replaced(by: marks, among: now).books).marked(marks, in: library)
        #expect(after.ids(among: now, in: library) == [1, 2])
        #expect(look.replaced(by: look.marks(of: [now[1]]), among: now).books.isEmpty)
    }

    /// Catches a private book that is lost for good because the disk it was moved to was away when it was looked for.
    @Test func aFileThatIsAwayIsNotOneThatWasLookedAt() throws {
        let kept = trail(keeping(try book(1, "Scan", holding: "a text")))
        #expect(!kept.found(among: [try book(2, "Away")]).isWhole)
        #expect(kept.found(among: [try book(3, "Other", holding: "b text")]).isWhole)
    }

    /// Catches a public book that is hidden for a private one with a file of the same name, whose place it then takes: once
    /// the private one is back, it would be shown.
    @Test func aNamesakeOfOtherContentTakesNoPlace() throws {
        let own = try book(1, "Diary", holding: "a text"), before = keeping(own)
        let namesake = Book(id: 2, key: "B/Diary", title: "Diary", author: "", topic: "Art", tags: [], autoTopic: false, files: ["Other.pdf"],
                            markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
        _ = try book(9, "Other", holding: "b text")
        let after = before.following([namesake], in: library, found: trail(before).found(among: [namesake]).books)
        #expect(after.ids(among: [namesake], in: library).isEmpty)
        #expect(after.ids(among: [own, namesake], in: library) == [1])
    }

    /// Catches a library that is searched for a deleted private book at every start.
    @Test func whatWasLookedForIsNotLookedForAgain() throws {
        let one = try book(1, "Justine", holding: "a text"), two = try book(2, "Other", holding: "b text"), kept = trail(keeping(one))
        #expect(kept.state(of: [one, two], in: library) == nil)
        let state = kept.state(of: [two], in: library)
        #expect(state != nil && state == kept.state(of: [two], in: library))
        #expect(state != kept.state(of: [two, try book(3, "New")], in: library))
    }

    /// Catches a damaged collection that is taken for an empty one: its books would be on the shelves with no word about it.
    @Test func aDamagedCollectionIsNotAnEmptyOne() {
        #expect(store.load() == PrivateVault())
        settings.set(Data("{".utf8), forKey: PrivateStore.key)
        #expect(store.load() == nil)
    }

    /// Catches a collection that is lost with the settings, though a spare of it was kept.
    @Test(arguments: [nil, Data("{".utf8)]) func theSpareTakesThePlaceOfALostCollection(left: Data?) throws {
        let vault = PrivateVault(collection: PrivateCollection().adding([try book(1, "Diary")], in: library))
        store.save(vault)
        settings.set(left, forKey: PrivateStore.key)
        #expect(store.load() == vault)
        #expect(settings.data(forKey: PrivateStore.key).map { $0 != left } == true)
        let mode = try FileManager.default.attributesOfItem(atPath: store.spare.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    /// Catches a new collection that wipes out the one that could not be read: another version may still read it.
    @Test func whatCouldNotBeReadIsKept() {
        let damaged = Data(#"{"collection":7}"#.utf8)
        settings.set(damaged, forKey: PrivateStore.key)
        store.save(PrivateVault())
        #expect(settings.data(forKey: PrivateStore.unreadableKey) == damaged)
    }

    /// Catches the same for the spare, where that was all that was left.
    @Test func aSpareThatCouldNotBeReadIsKept() throws {
        let damaged = Data(#"{"collection":7}"#.utf8)
        try FileManager.default.createDirectory(at: store.spare.deletingLastPathComponent(), withIntermediateDirectories: true)
        try damaged.write(to: store.spare)
        #expect(store.load() == nil)
        store.save(PrivateVault())
        #expect(try Data(contentsOf: store.spare.appendingPathExtension("unreadable")) == damaged)
        #expect(store.load() == PrivateVault())
    }

    /// Catches questions about the books that go to the Mac's proxy, and so off the Mac, instead of to the server beside us.
    @Test func whatIsOnThisMacIsAskedWithoutAProxy() throws {
        let proxies = try #require(LocalSession.shared.configuration.connectionProxyDictionary)
        for key in [kCFNetworkProxiesHTTPEnable, kCFNetworkProxiesHTTPSEnable, kCFNetworkProxiesSOCKSEnable, kCFNetworkProxiesProxyAutoConfigEnable] {
            #expect(proxies[key as String] as? Int == 0)
        }
    }
}
