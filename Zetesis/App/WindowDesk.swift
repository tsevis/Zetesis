import AppKit
import Foundation
import Observation
import os
import UniformTypeIdentifiers

/// The shop window: its topic, what the open services know about it, and what is chosen in it.
@MainActor @Observable
final class WindowDesk {
    /// The books of one topic, chosen and in order.
    struct Shelves {
        let toBuy: [WindowBook], free: [WindowBook]
    }

    /// What the books in the window depend on: when it changes, they are chosen again.
    struct State: Equatable {
        let books: Int, report: Int, evidence: Int
    }

    /// The library for which the missing books were weighed.
    struct Weighed: Hashable {
        let books: Int, report: Int, hasVectors: Bool
    }

    /// What a topic's window had, and what had been in it.
    struct Round {
        let seen: [WindowBook], standing: [WindowBook]
    }

    /// One book that is not about a topic, and how many like it left the window with it.
    struct Learned: Equatable {
        let topic: String, book: WindowBook, others: Int
    }

    /// Running: the part of the file that came, once its size is known.
    enum Download: Equatable {
        case running(Double?), done(URL), failed(String)
        var isRunning: Bool { if case .running = self { true } else { false } }
    }

    /// The topic the person chose; nil for the topic of the week.
    var topic: String? { didSet { if topic != oldValue { (chosen, learned) = (nil, nil) } } }
    /// The books that were in the window already, by topic; and what these were before each ring of the bell.
    private(set) var seen: [String: [WindowBook]] = [:]
    private(set) var before: [String: [Round]] = [:]
    /// The books in the window now, by topic: others that are found take the places after them.
    private(set) var standing: [String: [WindowBook]] = [:]
    let service = ShopService()
    var chosen: WindowBook?
    /// The page of the chosen book is to open at the places where the library's books name it.
    var isAtCitations = false
    /// What the person taught the window, by topic; and what the refused books say they are about, by their words.
    private(set) var lessons: [String: TopicLessons] = [:] { didSet { revision += 1 } }
    private(set) var meanings: [String: [Float]] = [:] { didSet { revision += 1 } }
    /// What the last "no" did, until it is read.
    var learned: Learned?
    /// The headings that the topics' names stand for.
    private(set) var headings: [String: [String]] = [:]
    /// What is known of the books the report misses; nil until they are weighed.
    private(set) var missing: [WindowJudge.Evidence]? { didSet { revision += 1 } }
    /// What the open services proposed, by topic, with the words they were asked and the library it was held against.
    private(set) var found: [String: (asked: [String], library: Weighed?, answer: WindowSearch.Answer)] = [:] { didSet { revision += 1 } }
    private(set) var revision = 0
    /// Cover numbers of Open Library, by the book's id.
    private(set) var covers: [String: Int] = [:]
    /// How far the question about a topic is; nil while nothing is asked.
    private(set) var progress: WindowProgress?
    var isLooking: Bool { progress != nil }
    /// Free scans of the books the report misses, by their ids; and how far the search for them is, from 0 to 1.
    private(set) var freeCopies: [String: WindowBook] = [:]
    private(set) var seeking: Double?
    /// The person asked for free copies of the books the library lacks; asked again by itself from then on.
    var seeksCopies = UserDefaults.standard.bool(forKey: WindowDesk.copiesKey) {
        didSet { UserDefaults.standard.set(seeksCopies, forKey: Self.copiesKey) }
    }
    private(set) var trouble: String?
    private(set) var downloads: [String: Download] = [:]
    /// The books of the downloads, the latest last.
    private(set) var downloaded: [WindowBook] = []
    /// The free books that were downloaded, the latest last, kept for each library: they are in the cart no more.
    private(set) var brought: [BroughtBook] = []
    @ObservationIgnored private var library: URL?
    @ObservationIgnored private var sought: Set<String> = []
    /// The window may ask Open Library and the Internet Archive. Off until the person opens it.
    var isOnline = UserDefaults.standard.bool(forKey: WindowDesk.onlineKey) {
        didSet {
            UserDefaults.standard.set(isOnline, forKey: Self.onlineKey)
            if isOnline { web.open() } else { goOffline() }
            let consent = OwnBooksConsent.after(switching: isOnline, from: oldValue, consent: asksAboutOwnBooks)
            if consent != asksAboutOwnBooks { asksAboutOwnBooks = consent }
        }
    }
    /// Open Library may be asked about the library's own books too. Nil: the person switched the internet on before
    /// this was so, and has not been asked.
    var asksAboutOwnBooks = UserDefaults.standard.object(forKey: WindowDesk.ownBooksKey) as? Bool {
        didSet {
            UserDefaults.standard.set(asksAboutOwnBooks, forKey: Self.ownBooksKey)
            onOwnBooks?()
        }
    }
    /// Called when the person allowed that, or took it back.
    @ObservationIgnored var onOwnBooks: (() -> Void)?

    private(set) var weighed: Weighed?
    @ObservationIgnored let web = OpenWeb()
    @ObservationIgnored let vectors = TextVectors()
    @ObservationIgnored private var counted: (revision: Int, words: TopicWords)?
    @ObservationIgnored private var chosenFor: (state: State, shelves: [String: Shelves])?
    @ObservationIgnored private let pictures = NSCache<NSURL, NSImage>()
    @ObservationIgnored private var looks = 0
    @ObservationIgnored private var errands: [String: Task<Void, Never>] = [:]
    private static let coverPixels = 900
    private static let onlineKey = "windowAsksTheInternet"
    private static let ownBooksKey = "windowAsksAboutOwnBooks"
    private static let copiesKey = "windowSeeksFreeCopies"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "window")

    /// Stops what is under way, and forgets what the services said.
    private func goOffline() {
        web.close()
        errands.values.forEach { $0.cancel() }
        (found, covers, trouble) = ([:], [:], nil)
        (freeCopies, sought, seeking) = ([:], [], nil)
        pictures.removeAllObjects()
        Task { await web.forget() }
    }

    init() { if isOnline { web.open() } }

    func clear() {
        errands.values.forEach { $0.cancel() }
        (topic, chosen, found, missing, headings) = (nil, nil, [:], nil, [:])
        (lessons, meanings, learned) = ([:], [:], nil)
        (seen, before, standing, weighed) = ([:], [:], [:], nil)
        service.stop()
        (covers, trouble, downloads) = ([:], nil, [:])
        (freeCopies, sought, seeking, downloaded) = ([:], [], nil, [])
        (brought, library) = ([], nil)
    }

    func open(_ library: URL) {
        self.library = library
        (seen, lessons, brought) = (SeenBooks.load(for: library), LessonStore.load(for: library), BroughtBooks.load(for: library))
    }

    /// The free copies of missing books that were not downloaded yet, by the ids of these.
    var copiesLeft: [String: WindowBook] {
        let left = Set(WindowPlan.left(of: Array(freeCopies.values), without: brought.map(\.book)).map(\.id))
        return freeCopies.filter { left.contains($0.value.id) }
    }

    /// Where a book that was downloaded is.
    func file(of book: WindowBook) -> URL? { brought.first { $0.id == book.id }?.file }

    /// A download that is not there any more, or is wanted again: the book can stand in the cart.
    func putBack(_ book: BroughtBook) {
        guard let library else { return }
        brought = brought.filter { $0.id != book.id }
        downloads[book.id] = nil
        BroughtBooks.save(brought, for: library)
    }

    /// The book has come, into the library that was open when it was asked for.
    private func note(_ book: WindowBook, at file: URL, for library: URL?) {
        guard let library else { return }
        let all = BroughtBooks.load(for: library).filter { $0.id != book.id } + [BroughtBook(book: book, path: file.path(percentEncoded: false))]
        BroughtBooks.save(all, for: library)
        if library == self.library { brought = all }
    }

    /// Keeps what the person taught, with what its books mean where that is known.
    func learn(_ taught: [String: TopicLessons], meaning: [String: [Float]] = [:], in library: URL) {
        meanings.merge(meaning) { _, new in new }
        lessons = taught
        LessonStore.save(taught, for: library)
    }

    func refused(in topic: String) -> RefusedBooks { RefusedBooks(lessons[topic]?.refused ?? [], vectors: meanings) }

    /// Opens the page of a book beside the window.
    func tell(of book: WindowBook, atCitations: Bool = false) { (chosen, isAtCitations) = (book, atCitations) }

    /// Puts away the books that are in a topic's window, for the next ones.
    func turn(_ topic: String, from plan: WindowPlan, in library: URL?) {
        before[topic, default: []].append(Round(seen: seen[topic] ?? [], standing: plan.places))
        remember(Round(seen: plan.seen(after: seen[topic] ?? []), standing: []), for: topic, in: library)
    }

    /// Brings back the books that were there before the last ring.
    func turnBack(_ topic: String, in library: URL?) {
        guard let last = before[topic]?.popLast() else { return }
        remember(last, for: topic, in: library)
    }

    /// The window shows these books now.
    func stand(_ books: [WindowBook], for topic: String) {
        if standing[topic] != books { standing[topic] = books }
    }

    private func remember(_ round: Round, for topic: String, in library: URL?) {
        (seen[topic], standing[topic], chosen) = (round.seen, round.standing, nil)
        if let library { SeenBooks.save(seen, for: library) }
    }

    /// The words of the library's titles, counted once for each state of the books.
    func words(revision: Int, titles: () -> [TopicWords.Title]) -> TopicWords {
        if let counted, counted.revision == revision { return counted.words }
        let words = TopicWords(titles())
        counted = (revision, words)
        return words
    }

    /// The books of a topic, chosen once for each state of what they depend on: every view asks for them.
    func shelves(for topic: String, state: State, choose: () -> Shelves) -> Shelves {
        if chosenFor?.state != state { chosenFor = (state, [:]) }
        if let made = chosenFor?.shelves[topic] { return made }
        let made = choose()
        chosenFor?.shelves[topic] = made
        return made
    }

    /// Weighs the books the report misses.
    func weigh(_ books: [LibraryReport.MissingBook], topics: [String], as state: Weighed, with search: WindowSearch) async {
        do {
            let named = try await search.headings(of: topics), weighed = try await search.weigh(books)
            let known = try await search.meanings(of: lessons.values.flatMap(\.refused))
            guard !Task.isCancelled else { return }
            meanings.merge(known) { _, new in new }
            (headings, missing, self.weighed) = (named, weighed, state)
        } catch {
            guard !Task.isCancelled else { return }
            (missing, trouble) = (missing ?? [], error.localizedDescription)
            Self.log.error("the missing books were not weighed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Asks the open services about a topic, once for the same words and the same library. What they said before stays in
    /// the window until the new answer is here.
    func look(for topic: String, asked: [String], with search: WindowSearch) async {
        let library = weighed
        guard isOnline, !asked.isEmpty, found[topic]?.asked != asked || found[topic]?.library != library else { return }
        looks += 1
        let look = looks
        (progress, trouble) = (WindowProgress(), nil)
        // Another topic may have been asked about meanwhile.
        defer { if look == looks { progress = nil } }
        do {
            let answer = try await search.look(about: asked, on: .now) { [weak self] now in
                guard let self, look == looks else { return }
                progress = now
            }
            guard !Task.isCancelled, isOnline else { return }
            trouble = answer.trouble
            if answer.trouble == nil {
                found[topic] = (asked, library, answer)
            } else if found[topic]?.asked != asked, !answer.toBuy.isEmpty || !answer.free.isEmpty {
                // Half an answer is better than none, but not than the one that is here. Asked again at the next visit.
                found[topic] = (asked, nil, answer)
            }
        } catch {
            guard !Task.isCancelled else { return }
            trouble = error.localizedDescription
            Self.log.error("the window was not filled: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Looks for free scans of the books the report misses, once for the same books.
    func seekCopies(of books: [WindowBook], with search: WindowSearch) async {
        let new = books.filter { !sought.contains($0.id) }
        guard isOnline, seeksCopies, !new.isEmpty else { return }
        (seeking, trouble) = (0, nil)
        defer { seeking = nil }
        let refused = await search.freeCopies(of: new, on: .now) { [weak self] done, copies in
            guard let self, isOnline else { return }
            seeking = done
            freeCopies.merge(copies) { old, _ in old }
        }
        guard !Task.isCancelled, isOnline else { return }
        trouble = refused
        if refused == nil { sought.formUnion(new.map(\.id)) }
    }

    /// The covers of the books cited by the library, which only their titles are known of.
    func lookForCovers(of books: [WindowBook]) async {
        for book in books where isOnline && book.cover == nil && book.scan == nil && covers[book.id] == nil {
            guard !Task.isCancelled, let address = OpenLibrary.search(for: book) else { return }
            do {
                covers[book.id] = try await OpenLibrary.cover(in: web.data(at: address), of: book) ?? 0
            } catch {
                if error is DecodingError { await web.forget(address) }
                Self.log.info("no cover: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func picture(of book: WindowBook) async -> NSImage? {
        let number = book.cover ?? covers[book.id].flatMap { $0 > 0 ? $0 : nil }
        guard isOnline, let address = book.scan.flatMap(InternetArchive.cover) ?? number.flatMap(OpenLibrary.cover) else { return nil }
        if let picture = pictures.object(forKey: address as NSURL) { return picture }
        do {
            // Open Library answers with a single dot when it has no picture.
            guard let picture = try await Self.cover(from: web.data(at: address)), picture.size.width > 20, isOnline else { return nil }
            pictures.setObject(picture, forKey: address as NSURL)
            return picture
        } catch {
            return nil  // the book keeps its cloth binding
        }
    }

    /// Read no larger than it is shown, whatever size it says it has.
    private static func cover(from data: Data) -> NSImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: coverPixels] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let kind = CGImageSourceGetType(source) as String?, [UTType.jpeg, .png, .gif].contains(where: { $0.identifier == kind }),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              !CoverPicture.isPlain(image) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    func startDownload(_ book: WindowBook, into library: URL?) {
        guard downloads[book.id]?.isRunning != true else { return }
        downloaded = downloaded.filter { $0.id != book.id } + [book]
        errands[book.id] = Task {
            await download(book, into: library)
            errands[book.id] = nil
        }
    }

    func stopDownload(_ book: WindowBook) { errands[book.id]?.cancel() }

    /// Puts away what is told of a download that ended.
    func forgetDownload(_ book: WindowBook) {
        guard downloads[book.id]?.isRunning != true else { return }
        downloads[book.id] = nil
        downloaded.removeAll { $0.id == book.id }
    }

    /// Says no more of a download that ended; the page of the book still knows where it is.
    func passOver(_ book: WindowBook) {
        guard downloads[book.id]?.isRunning != true else { return }
        downloaded.removeAll { $0.id == book.id }
    }

    /// Asks where to put a free book, then brings it there.
    private func download(_ book: WindowBook, into library: URL?) async {
        guard isOnline, let scan = book.scan, let list = InternetArchive.files(scan) else { return }
        downloads[book.id] = .running(nil)
        do {
            guard let file = try await InternetArchive.pdf(in: web.data(at: list)) else { throw OpenWeb.Failure.noPDF }
            let panel = NSSavePanel()
            (panel.nameFieldStringValue, panel.directoryURL, panel.allowedContentTypes) = (book.fileName, library, [.pdf])
            let size = file.bytes.map { $0.formatted(.byteCount(style: .file)) } ?? "?"
            panel.message = String(localized: "\(file.name) from the Internet Archive (archive.org), \(size)")
            // The internet may have been switched off while the panel was open.
            guard await panel.begin() == .OK, let target = panel.url, isOnline, !Task.isCancelled else {
                downloads[book.id] = nil
                return
            }
            try await web.download(file, of: scan, to: target) { [weak self] part in
                Task { @MainActor in if self?.downloads[book.id]?.isRunning == true { self?.downloads[book.id] = .running(part) } }
            }
            downloads[book.id] = .done(target)
            note(book, at: target, for: library)
        } catch {
            downloads[book.id] = Task.isCancelled ? nil : .failed(error.localizedDescription)
        }
    }
}
