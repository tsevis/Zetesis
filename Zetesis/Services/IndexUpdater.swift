import AppKit
import CoreServices
import Foundation
import Observation

/// Runs the indexing engine (EngineSwift) and watches the library folder for changes.
@MainActor @Observable
final class IndexUpdater {
    enum Phase: String {
        case idle, waiting, checking, resting, inventory, text, classify, index, topics, papers, books, report, ocr, meaning

        var label: String {
            switch self {
            case .idle: ""
            case .waiting: String(localized: "Waiting for the copy to finish…")
            case .checking: String(localized: "Checking the index…")
            case .resting: String(localized: "Waiting for the Mac to have room for it…")
            case .inventory: String(localized: "Listing books…")
            case .text: String(localized: "Reading text…")
            case .classify: String(localized: "Sorting new books…")
            case .index: String(localized: "Updating the index…")
            case .topics: String(localized: "Topic folders…")
            case .papers: String(localized: "Telling papers from books…")
            case .books: String(localized: "Comparing books for topics…")
            case .report: String(localized: "Looking for missing and duplicate books…")
            case .ocr: String(localized: "Recognising scanned pages…")
            case .meaning: String(localized: "Preparing search by meaning…")
            }
        }
    }

    private(set) var phase: Phase = .idle
    private(set) var isRunning = false
    private(set) var booksExtracted = 0
    /// Scanned books recognised so far in this run, and how many were waiting.
    private(set) var recognition: (done: Int, total: Int)?
    /// Books described for topics or for search by meaning so far in this run, and how many were waiting.
    private(set) var describing: (done: Int, total: Int)?
    /// Scanned books with Greek titles left unread because Tesseract is not installed, as of the last
    /// run that reached text recognition.
    private(set) var greekBooksWaiting = 0
    private(set) var lastError: String?
    /// Called on the main actor after every run, whatever it printed: the index may have changed even
    /// when a run failed half-way, and reloading the book list is cheap.
    var onFinish: (() -> Void)?

    /// How long to wait before trying again when another update (the LaunchAgent's) holds the lock.
    /// That one may be recognising scanned books for hours, and it indexes new books itself.
    static let busyRetry: Duration = .seconds(300)
    /// The engine's exit status when most of the library is missing (EngineSwift, LibraryUnreachable.status).
    static let unreachableExit: Int32 = 75

    /// The engine's exit status when the disk is full (EngineSwift, DiskFull.status).
    static let diskFullExit: Int32 = 74

    private var process: Process?
    private var rerunWanted = false
    /// The index was found damaged: the next run looks it through first, and mends it.
    private var checkWanted = false
    private var isChecking = false
    private var lastCheck: ContinuousClock.Instant?
    /// A run that ended by a crash is begun again once; a second crash is told.
    private var hasCrashed = false
    /// Between two checks of an index that cannot be read, or a damage that no copy mends would be looked for without end.
    private static let betweenChecks: Duration = .seconds(3600)
    /// Set by stop(): the exit that follows was asked for, not a failure to report.
    private var stopRequested = false
    private var wasBusy = false
    private var watcher: FolderWatcher?
    private var library: URL?
    private var quitObserver: NSObjectProtocol?

    func start(library: URL) {
        // Another library's run could go on for hours; the new library's run follows once it has stopped.
        if let previous = self.library, previous != library { stop() }
        self.library = library
        // The engine is a separate process: without this it would go on recognising scans for hours
        // after the app quit, even with background updates switched off.
        quitObserver = quitObserver ?? NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        watcher = FolderWatcher(folders: [library] + LibraryFolders.urls(for: library)) { [weak self] in self?.folderChanged() }
        run(now: true)
    }

    /// Brings the index up to date. `now` skips the engine's wait for copies to settle; `full` rebuilds.
    func run(now: Bool = true, full: Bool = false) {
        guard let library else { return }
        guard !isRunning else {
            rerunWanted = true
            return
        }
        // Set before anything that can spin the run loop, so a folder event cannot start a second run.
        isRunning = true
        booksExtracted = 0
        recognition = nil
        describing = nil
        lastError = nil
        wasBusy = false
        do {
            try launch(library: library, now: now, full: full)
        } catch {
            isRunning = false
            lastError = error.localizedDescription
        }
    }

    /// Has the engine look the index through and mend it, at once or after the run that goes on.
    func mendIndex() {
        guard lastCheck.map({ ContinuousClock.now - $0 >= Self.betweenChecks }) ?? true else { return }
        (checkWanted, lastCheck) = (true, .now)
        run(now: true)
    }

    private func launch(library: URL, now: Bool, full: Bool) throws {
        let process = try EngineProgram.process(["update"] + (now ? ["--now"] : []) + (full ? ["--full"] : []) + (checkWanted ? ["--check"] : []), library: library)
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let reader = output.fileHandleForReading
        reader.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor in self?.consume(text) }
        }
        process.terminationHandler = { [weak self] finished in
            reader.readabilityHandler = nil
            let rest = String(data: reader.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let status = finished.terminationStatus, crashed = finished.terminationReason == .uncaughtSignal
            Task { @MainActor in
                self?.consume(rest)
                self?.finished(status: status, crashed: crashed)
            }
        }
        try process.run()
        (isChecking, checkWanted) = (checkWanted, false)
        self.process = process
    }

    /// Asks the running engine to stop (SIGTERM); it ends the program it is waiting for and exits.
    func stop() {
        guard isRunning else { return }
        stopRequested = true
        process?.terminate()
    }

    private func consume(_ text: String) {
        guard isRunning else { return }
        for line in text.split(separator: "\n") {
            if line.hasPrefix("@phase "), let p = Phase(rawValue: String(line.dropFirst(7))) {
                phase = p
                if p != .ocr { recognition = nil }
                if p != .meaning && p != .books { describing = nil }
            } else if line == "@busy" {
                wasBusy = true
            } else if line.hasPrefix("text: ") {
                booksExtracted += 1
            } else if line.hasPrefix("@ocr-waiting "), let n = Int(line.dropFirst(13)) {
                greekBooksWaiting = n
            } else if line.hasPrefix("@ocr ") {
                let numbers = line.split(separator: " ").dropFirst().compactMap { Int($0) }
                if numbers.count == 2 { recognition = (numbers[0], numbers[1]) }
            } else if line.hasPrefix("@meaning ") || line.hasPrefix("@books ") {
                let numbers = line.split(separator: " ").dropFirst().compactMap { Int($0) }
                if numbers.count == 2 {
                    describing = (numbers[0], numbers[1])
                    recognition = nil  // Pages with garbled text are read after the scanned books, in the same phase.
                }
            } else if line == "@indexed" || line.hasPrefix("@done ") {
                // The index changed while the run goes on (text recognition can take hours).
                onFinish?()
            }
        }
    }

    private func finished(status: Int32, crashed: Bool) {
        isRunning = false
        phase = .idle
        process = nil
        let wasStopped = stopRequested
        stopRequested = false
        // Another update was at work, and this one looked at nothing.
        if wasBusy, isChecking { checkWanted = true }
        if crashed, !wasStopped, !hasCrashed {
            hasCrashed = true
            onFinish?()
            return run(now: true)
        }
        if status == 0 { hasCrashed = false }
        if status == Self.unreachableExit {
            lastError = String(localized: "Most of the library’s books are missing (is a disk disconnected?). The index was left as it was; if they were removed on purpose, rebuild the index in Settings.")
        } else if status == Self.diskFullExit {
            lastError = String(localized: "The Mac’s disk is full, and the update stopped. Nothing was lost; it goes on once there is room.")
        } else if status != 0 && !wasStopped {
            lastError = String(localized: "The update failed (code \(status)). Details: \(LibraryLocation.log.path)")
        }
        onFinish?()
        if rerunWanted {
            rerunWanted = false
            run(now: false)
        } else if wasBusy {
            Task { [weak self] in
                try? await Task.sleep(for: Self.busyRetry)
                self?.run(now: true)
            }
        }
    }

    private func folderChanged() {
        // The engine itself waits until the folder has been quiet for a while before indexing.
        run(now: false)
    }
}

/// Watches a folder tree with FSEvents, ignoring the engine's own folders.
final class FolderWatcher: @unchecked Sendable {
    private var stream: FSEventStreamRef?
    private let onChange: @MainActor () -> Void
    private static let ignored = ["/_SEARCH/", "/_ΘΕΜΑΤΑ/", "/_Topics/", "/\(AsideFolder.name)/", "/.DS_Store"]
    private static let latency: CFTimeInterval = 5

    init(folders: [URL], onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            let relevant = list.prefix(count).contains { path in !FolderWatcher.ignored.contains { path.contains($0) } }
            if relevant { MainActor.assumeIsolated { watcher.onChange() } }
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents)
        stream = FSEventStreamCreate(nil, callback, &context, folders.map(\.path) as CFArray,
                                     FSEventStreamEventId(kFSEventStreamEventIdSinceNow), Self.latency, flags)
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }
}
