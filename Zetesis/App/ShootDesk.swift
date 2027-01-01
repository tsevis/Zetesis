import AppKit
import Observation
import UniformTypeIdentifiers

/// The new shoots: papers the library lacks that grew from its own, as OpenAlex knows them.
@MainActor @Observable
final class ShootDesk {
    typealias Download = WindowDesk.Download

    /// OpenAlex may be asked about the library's papers, and arXiv for the pages of new ones. Off until the person opens it.
    var isOnline = UserDefaults.standard.bool(forKey: ShootDesk.onlineKey) {
        didSet {
            UserDefaults.standard.set(isOnline, forKey: Self.onlineKey)
            if isOnline { web.open() } else { goOffline() }
        }
    }
    private(set) var kept: ShootStore.Kept?
    /// How far the search is, from 0 to 1; nil while there is none.
    private(set) var progress: Double?
    private(set) var trouble: String?
    private(set) var downloads: [String: Download] = [:]

    @ObservationIgnored private let web = OpenWeb(hosts: OpenWeb.paperHosts)
    @ObservationIgnored private var search: Task<Void, Never>?
    @ObservationIgnored private var errands: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var library: URL?
    @ObservationIgnored private var counted: (state: [Int], owned: NewShoots.Owned)?
    private static let onlineKey = "papersAskTheInternet"
    /// Of shoots older than this many days new ones are looked for.
    private static let freshFor = 30

    init() { if isOnline { web.open() } }

    /// Nothing was looked for, or it was long ago.
    var isStale: Bool { kept.map { $0.date < Calendar.current.date(byAdding: .day, value: -Self.freshFor, to: .now) ?? .distantPast } ?? true }

    func open(_ library: URL) { (self.library, kept) = (library, isOnline ? ShootStore.load(for: library) : nil) }

    func clear() {
        stop()
        (library, kept, trouble, downloads) = (nil, nil, nil, [:])
    }

    /// Stops what is under way, and forgets what the catalogue said.
    private func goOffline() {
        web.close()
        stop()
        (kept, trouble, downloads) = (nil, nil, [:])
        ShootStore.forget()
    }

    private func stop() {
        search?.cancel()
        errands.values.forEach { $0.cancel() }
        (search, errands, progress) = (nil, [:], nil)
    }

    /// A question that is on its way names papers that may not be asked about any more.
    func stopLooking() {
        search?.cancel()
        (search, progress) = (nil, nil)
    }

    /// Asks the catalogue about the papers, once at a time.
    func look(for seeds: [NewShoots.Seed], owned: NewShoots.Owned) {
        guard isOnline, progress == nil, let library, !seeds.isEmpty else { return }
        (progress, trouble) = (0, nil)
        let since = Course.today(in: Calendar.current.component(.year, from: .now)), web = web
        search = Task { [weak self] in
            // The questions name the person's papers: only the answer is kept.
            let answer = await ShootSearch { try await web.data(at: $0, isKept: false) }
                .look(for: seeds, owned: owned, since: since) { [weak self] in if !Task.isCancelled { self?.progress = $0 } }
            guard !Task.isCancelled, let self, isOnline, self.library == library else { return }
            (progress, trouble) = (nil, answer.trouble)
            // An answer cut short does not take the place of a whole one.
            guard answer.trouble == nil || kept == nil && !answer.shoots.isEmpty else { return }
            let found = ShootStore.Kept(date: .now, shoots: answer.shoots, known: answer.known)
            kept = found
            if answer.trouble == nil { ShootStore.save(found, for: library) }
        }
    }

    /// What the library has, worked out once for each state of it.
    func owned(for state: [Int], _ make: () -> NewShoots.Owned) -> NewShoots.Owned {
        if let counted, counted.state == state { return counted.owned }
        let owned = make()
        counted = (state, owned)
        return owned
    }

    // MARK: - Bringing one

    func startDownload(_ shoot: Shoot) {
        guard isOnline, !shoot.arxiv.isEmpty, downloads[shoot.id]?.isRunning != true else { return }
        // Taken from now on, so that a second click opens no second panel.
        downloads[shoot.id] = .running(nil)
        errands[shoot.id] = Task { await download(shoot) }
    }

    func stopDownload(_ shoot: Shoot) {
        errands[shoot.id]?.cancel()
        downloads[shoot.id] = nil
    }

    /// Asks where to put it, then brings it there from arXiv.
    private func download(_ shoot: Shoot) async {
        let panel = NSSavePanel()
        (panel.nameFieldStringValue, panel.directoryURL, panel.allowedContentTypes) = (shoot.fileName, library, [.pdf])
        panel.message = String(localized: "\(shoot.arxiv) from arXiv (arxiv.org)")
        let isChosen = await withTaskCancellationHandler { await panel.begin() == .OK } onCancel: {
            Task { @MainActor in panel.cancel(nil) }
        }
        // Stopped while the panel was open: the place may be another's by now.
        guard !Task.isCancelled else { return }
        guard isChosen, let target = panel.url, isOnline else {
            downloads[shoot.id] = nil
            return
        }
        do {
            try await web.download(paper: shoot.arxiv, to: target)
            if !Task.isCancelled { downloads[shoot.id] = .done(target) }
        } catch {
            if !Task.isCancelled { downloads[shoot.id] = .failed(error.localizedDescription) }
        }
    }
}
