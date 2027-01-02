import CoreGraphics
import Foundation
import Observation
import os

/// The covers of the open library: makes the missing ones in the background and hands out their pictures.
@MainActor @Observable
final class CoverDesk {
    enum Size: Int, Sendable {
        case tile = 96
        case full = 640
    }

    /// By book key; grows while covers are made.
    private(set) var traits: [String: CoverTraits] = [:]
    /// Covers made so far in this run, and how many were missing; nil when none are being made.
    private(set) var progress: (done: Int, total: Int)?

    /// PDFs opened at once. More would keep the library's disk from the engine, which reads it too.
    private static let atOnce = 3
    /// The shelves are laid out again for every batch, so covers are shown in batches.
    private static let batch = 24
    private static let cacheLimit = 256 * 1024 * 1024
    nonisolated private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "covers")

    @ObservationIgnored private var store: CoverStore?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var books: Set<String> = []
    /// Keys of the books on screen, shelf by shelf: their covers are made first.
    @ObservationIgnored private var wanted: [Int: [String]] = [:]
    @ObservationIgnored private let firstPages = FirstPages()
    @ObservationIgnored private let pictures: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = cacheLimit
        return cache
    }()

    func traits(for book: Book) -> CoverTraits { traits[book.key]?.dyed(seed: book.id) ?? .cloth(seed: book.id) }

    /// Makes the covers that are missing. Called whenever shelves are shown or the books change.
    func prepare(_ list: [Book], library: URL) {
        let store = CoverStore(library: library)
        let keys = Set(list.map(\.key))
        guard store.folder != self.store?.folder || keys != books else { return }
        if store.folder != self.store?.folder { clear() }
        self.store = store
        books = keys
        work?.cancel()
        work = Task { await make(list, store: store, library: library) }
    }

    func clear() {
        work?.cancel()
        (work, store, progress) = (nil, nil, nil)
        (traits, books, wanted) = ([:], [], [:])
        pictures.removeAllObjects()
    }

    /// Carts ask for their covers like shelves do, under numbers no shelf has.
    static func cartShelf(_ cart: Int = 0) -> Int { -1 - cart }
    /// The decks of the rack of duplicates, apart from the carts.
    static func rackShelf(_ deck: Int) -> Int { -10_000 - deck }
    /// The book in front in the sorting room.
    static let tableShelf = -900_000
    /// Each row of the list of books that is in view.
    static func listShelf(_ book: Int64) -> Int { -2_000_000_000 - Int(book) }

    /// The books on a shelf that came into view; none when it has left.
    func want(_ keys: [String], shelf: Int) { wanted[shelf] = keys.isEmpty ? nil : keys }

    func cached(_ key: String, _ size: Size) -> CGImage? { pictures.object(forKey: Self.name(key, size)) }

    /// The book's picture, or nil when it has none or it has not been made yet.
    func picture(_ key: String, _ size: Size) async -> CGImage? {
        if let cached = cached(key, size) { return cached }
        guard let store, let kind = traits[key]?.kind, kind != .missing else { return nil }
        let image = await Task.detached(priority: .userInitiated) { store.picture(for: key, side: size.rawValue) }.value
        guard let image, store.folder == self.store?.folder else { return nil }
        pictures.setObject(image, forKey: Self.name(key, size), cost: image.bytesPerRow * image.height)
        return image
    }

    /// The first page of a paper, made when it is first asked for; nil when the file is out of reach.
    func firstPage(of book: Book, number: Int, library: URL) async -> CGImage? {
        let key = "\(book.key)#\(number)"
        if let cached = cached(key, .full) { return cached }
        let store = CoverStore(library: library)
        guard let pdf = book.mainPDF,
              let image = await firstPages.picture(key, page: number, of: LibraryLocation.url(pdf, in: library), store) else { return nil }
        pictures.setObject(image, forKey: Self.name(key, .full), cost: image.bytesPerRow * image.height)
        return image
    }

    private static func name(_ key: String, _ size: Size) -> NSString { "\(size.rawValue)#\(key)" as NSString }

    // MARK: - Making them

    private func make(_ list: [Book], store: CoverStore, library: URL) async {
        if traits.isEmpty {
            let kept = await Task.detached { store.load() }.value
            guard !Task.isCancelled else { return }
            traits = kept
        }
        var missing = Dictionary(list.filter { traits[$0.key] == nil && $0.mainPDF != nil }.map { ($0.key, $0) },
                                 uniquingKeysWith: { first, _ in first })
        guard !missing.isEmpty else { return progress = nil }
        var order = list.map(\.key).filter { missing[$0] != nil }[...]
        let total = missing.count
        var made: [String: CoverTraits] = [:], done = 0
        progress = (0, total)

        // The books on screen first, then the rest in order.
        func next() -> Book? {
            for shelf in wanted.keys.sorted() {
                if let key = wanted[shelf]?.first(where: { missing[$0] != nil }) { return missing.removeValue(forKey: key) }
            }
            while let key = order.popFirst() { if let book = missing.removeValue(forKey: key) { return book } }
            return nil
        }
        await withTaskGroup(of: (String, CoverTraits?).self) { group in
            for _ in 0..<Self.atOnce {
                guard let book = next() else { break }
                group.addTask(priority: .utility) { (book.key, Self.cover(of: book, store: store, library: library)) }
            }
            while let (key, result) = await group.next() {
                done += 1
                if let result { made[key] = result }
                if made.count >= Self.batch {
                    show(made, done: done, total: total, store: store)
                    made = [:]
                }
                guard !Task.isCancelled, let book = next() else { continue }
                group.addTask(priority: .utility) { (book.key, Self.cover(of: book, store: store, library: library)) }
            }
        }
        // Another library, or the same one with other books, may have taken over.
        guard store.folder == self.store?.folder else { return }
        show(made, done: done, total: total, store: store)
        guard !Task.isCancelled else { return }
        progress = nil
        // Files out of reach: the next call tries them again.
        if list.contains(where: { $0.mainPDF != nil && traits[$0.key] == nil }) { books = [] }
    }

    private func show(_ made: [String: CoverTraits], done: Int, total: Int, store: CoverStore) {
        guard store.folder == self.store?.folder else { return }
        traits = traits.merging(made) { $1 }
        if !Task.isCancelled { progress = (done, total) }
        let all = traits
        do { try store.save(all) } catch { Self.log.error("covers not saved: \(error.localizedDescription)") }
    }

    /// nil when the file is out of reach (the disk was unplugged): it is tried again another time.
    nonisolated private static func cover(of book: Book, store: CoverStore, library: URL) -> CoverTraits? {
        guard let pdf = book.mainPDF else { return nil }
        let url = LibraryLocation.url(pdf, in: library)
        guard (try? url.checkResourceIsReachable()) == true else { return nil }
        return autoreleasepool {
            let made: CoverMaker.Made
            do { made = try CoverMaker.make(pdf: url, book: book) } catch PageArtist.Trouble.file { return .cloth(seed: book.id) } catch { return nil }
            guard let picture = made.picture else { return made.traits }
            do {
                try store.keep(picture, for: book.key)
                return made.traits
            } catch {
                log.error("cover not kept: \(error.localizedDescription)")
                return nil
            }
        }
    }
}
