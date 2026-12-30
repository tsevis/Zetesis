import CoreSpotlight
import Foundation
import OSLog
import PDFKit

/// Hands the library's books over to Spotlight, on this Mac only. What was handed over is remembered beside the app's
/// other data under a number that Spotlight keeps too: if either was lost, everything is handed over again.
actor SpotlightIndex {
    struct Wanted: Sendable {
        let books: [Book]
        let hidden: Set<Int64>
        /// The files of the books that carry notes, by the book's key.
        let noted: [String: URL]
        let library: String
    }

    private struct Record: Codable { let stamp: String, known: SpotlightPlan.Known }

    private static let file = LibraryLocation.supportFolder.appending(path: "spotlight.json")
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "spotlight")
    private static let atOnce = 500, longestNotes = 20_000

    private static let forgottenKey = "spotlightForgotten"

    private let index = CSSearchableIndex(name: "books")
    /// The private books, by key. It may grow while books are being handed over.
    private var hidden: Set<String> = []

    /// Takes private books out at once, also in the middle of a handing over.
    func hide(_ keys: Set<String>) async {
        hidden = keys
        guard !keys.isEmpty, CSSearchableIndex.isIndexingAvailable() else { return }
        do { try await index.deleteSearchableItems(withIdentifiers: Array(keys)) } catch {
            // The next handing over starts from nothing.
            try? FileManager.default.removeItem(at: Self.file)
            Self.log.error("Spotlight did not take private books out: \(error.localizedDescription)")
        }
    }

    func tell(_ wanted: Wanted) async {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        do {
            let record = try? JSONDecoder().decode(Record.self, from: Data(contentsOf: Self.file))
            let kept = try? await index.fetchLastClientState()
            let known = record.flatMap { kept == Data($0.stamp.utf8) ? $0.known : nil } ?? .nothing
            let stamps = wanted.noted.compactMapValues(Self.stamp)
            let plan = SpotlightPlan(books: wanted.books, hidden: wanted.hidden, notes: stamps, library: wanted.library, known: known)
            guard !plan.isEmpty else { return }
            // Whatever goes wrong from here on, nothing is taken for known.
            try? FileManager.default.removeItem(at: Self.file)
            UserDefaults.standard.set(false, forKey: Self.forgottenKey)
            if plan.startsAnew { try await index.deleteAllSearchableItems() }
            // The private ones first.
            if !plan.remove.isEmpty { try await index.deleteSearchableItems(withIdentifiers: Array(plan.remove)) }
            let new = wanted.books.filter { plan.add.contains($0.key) && !wanted.hidden.contains($0.id) }
            for start in stride(from: 0, to: new.count, by: Self.atOnce) {
                let some = new[start..<min(start + Self.atOnce, new.count)].filter { !hidden.contains($0.key) }
                var items: [CSSearchableItem] = []
                for book in some {
                    items.append(autoreleasepool { Self.item(book, notes: stamps[book.key] == nil ? nil : wanted.noted[book.key]) })
                    // Reading notes takes time, and a book may have to be hidden meanwhile.
                    await Task.yield()
                }
                try await index.indexSearchableItems(items)
                // Hidden while these were on their way.
                let late = some.map(\.key).filter(hidden.contains)
                if !late.isEmpty { try await index.deleteSearchableItems(withIdentifiers: late) }
            }
            let stamp = UUID().uuidString
            index.beginBatch()
            try await index.endBatch(withClientState: Data(stamp.utf8))
            try JSONEncoder().encode(Record(stamp: stamp, known: plan.after)).write(to: Self.file, options: .atomic)
        } catch {
            Self.log.error("Spotlight was not told: \(error.localizedDescription)")
        }
    }

    /// The person does not want the books there. Asked at every launch, until it was done.
    func forget() async {
        guard !UserDefaults.standard.bool(forKey: Self.forgottenKey) else { return }
        try? FileManager.default.removeItem(at: Self.file)
        do {
            try await index.deleteAllSearchableItems()
            UserDefaults.standard.set(true, forKey: Self.forgottenKey)
        } catch { Self.log.error("Spotlight did not forget: \(error.localizedDescription)") }
    }

    private static func item(_ book: Book, notes: URL?) -> CSSearchableItem {
        let about = CSSearchableItemAttributeSet(contentType: .content)
        (about.title, about.displayName) = (book.title, book.title)
        if !book.author.isEmpty { (about.authorNames, about.creator) = ([book.author], book.author) }
        about.keywords = book.tags + (book.topic.isEmpty ? [] : [book.topic])
        about.contentDescription = [book.author, book.topic.isEmpty ? "" : Topic.displayName(book.topic)].filter { !$0.isEmpty }.joined(separator: " · ")
        about.pageCount = book.pages as NSNumber
        about.textContent = notes.flatMap(words)
        let item = CSSearchableItem(uniqueIdentifier: book.key, domainIdentifier: "books", attributeSet: about)
        item.expirationDate = .distantFuture
        return item
    }

    private static func stamp(_ file: URL) -> String? {
        NoteCounter.Stamp(of: file).map { "\($0.bytes):\($0.modified.timeIntervalSince1970)" }
    }

    /// What the reader wrote in the book's notes.
    private static func words(_ file: URL) -> String? {
        guard let document = PDFDocument(url: file) else { return nil }
        let notes = (0..<document.pageCount).compactMap(document.page(at:)).flatMap(\.annotations)
            .filter { NoteKind.isNote($0.type ?? "") }.compactMap(\.contents).filter { !$0.isEmpty }
        return notes.isEmpty ? nil : String(notes.joined(separator: "\n").prefix(longestNotes))
    }
}
