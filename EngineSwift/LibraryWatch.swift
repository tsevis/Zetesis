import Foundation
import os

/// What macOS keeps running while background updates are on. It sleeps, and starts an update of a library when
/// something in it changes, when its disk is back, and once an hour. One update at a time.
final class LibraryWatch {
    private struct Library {
        let home: EngineHome, folders: [PosixPath]
        /// Which folders stand there now: another disk under the same name is another folder.
        let places: [String]
    }

    /// The libraries in which something changed, told from the threads of FSEvents.
    private final class Changes: Sendable {
        private let changed = OSAllocatedUnfairLock(initialState: Set<String>()), bell = DispatchSemaphore(value: 0)

        func note(_ id: String) {
            changed.withLock { _ = $0.insert(id) }
            bell.signal()
        }
        func has(_ id: String) -> Bool { changed.withLock { $0.contains(id) } }
        func forget(_ id: String) { changed.withLock { _ = $0.remove(id) } }
        func ring() { bell.signal() }
        func wait(_ seconds: Double) {
            _ = bell.wait(timeout: .now() + seconds)
            while bell.wait(timeout: .now()) == .success {}
        }
    }

    private static let hour = 3600.0, shortTick = 0.5, stopSeconds = 5.0
    /// The update that runs, for the signal that ends this program.
    private static let child = OSAllocatedUnfairLock<pid_t?>(initialState: nil)

    private let person: String, support: PosixPath, program: PosixPath, tick: Double
    private let changes = Changes()
    private var libraries: [String: Library] = [:], events: [String: FolderEvents] = [:], recordEvents: FolderEvents?
    private var updated: [String: Double] = [:]
    private var running: (id: String, process: pid_t, programs: HelperProgram)?

    init(person: String, program: PosixPath, tick: Double = 60) {
        (self.person, self.program, self.tick) = (person, program, tick)
        support = PosixPath(person) / "Library/Application Support/Zetesis"
    }

    /// Until told otherwise, or until the app was replaced by another version: macOS then starts that one's.
    func run(while goesOn: () -> Bool = { true }) throws {
        let records = BackgroundUpdates.folder(in: support), version = place(program)
        try records.makeOwnFolder()
        recordEvents = FolderEvents([records.resolved()], apart: support / "-") { [changes] in changes.ring() }
        defer { Self.stopChild() }
        while goesOn(), place(program) == version {
            readRecords(records)
            tendUpdate()
            if running == nil, let id = next() { try start(id) }
            changes.wait(running == nil ? tick : min(tick, Self.shortTick))
        }
    }

    // MARK: The libraries

    private func readRecords(_ folder: PosixPath) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.text)) ?? []
        var found: [String: Library] = [:]
        for name in names where name.hasSuffix(".json") {
            guard let data = try? (folder / name).contents(), let record = try? JSONDecoder().decode(BackgroundUpdates.Record.self, from: data),
                  let home = try? EngineHome(environment: environment(record)), name == "\(home.libraryID).json" else { continue }
            let folders = [home.library] + home.folders.all.map { $0.resolved() }
            found[home.libraryID] = Library(home: home, folders: folders, places: folders.map(place))
        }
        for (id, library) in found {
            let before = libraries[id]
            guard before?.places != library.places || events[id] == nil else { continue }
            events[id] = FolderEvents(library.folders, apart: support) { [changes] in changes.note(id) }
            if before != nil { changes.note(id) }
        }
        events = events.filter { found[$0.key] != nil }
        libraries = found
    }

    /// The one that waits longest, so that a folder that changes all the time does not keep the others from theirs.
    private func next() -> String? {
        libraries.keys.filter(isDue).min { (updated[$0] ?? 0, $0) < (updated[$1] ?? 0, $1) }
    }

    private func isDue(_ id: String) -> Bool {
        guard let library = libraries[id], library.folders[0].isFolder,
              changes.has(id) || secondsNow() - (updated[id] ?? 0) >= Self.hour, !isInApp(library) else { return false }
        // Another update of it runs, and may be past what changed: this waits for its end.
        return (try? FileLock.unlessHeld(library.home.updateLock, {})) ?? false
    }

    /// The library is open in the app, which sees to it itself (Zetesis/Services/OpenLibraryLock.swift).
    private func isInApp(_ library: Library) -> Bool {
        let file = support / "app.lock"
        guard file.exists, (try? FileLock.unlessHeld(file, {})) == false, let path = try? file.contents() else { return false }
        return PosixPath(String(decoding: path, as: UTF8.self)).resolved().text == library.home.library.text
    }

    /// What stands at a path; empty when nothing does.
    private func place(_ path: PosixPath) -> String {
        var file = stat()
        guard stat(path.text, &file) == 0 else { return "" }
        return "\(file.st_dev):\(file.st_ino)"
    }

    // MARK: The updates

    private func start(_ id: String) throws {
        guard let library = libraries[id] else { return }
        changes.forget(id)
        updated[id] = secondsNow()
        let programs = library.home.programs, process = try programs.start([program.text, "update", "--watched"])
        // Ended by a signal it can answer, so that it ends what it started: not as the programs that read books.
        Self.child.withLock { $0 = process }
        Running.remove(process)
        running = (id, process, programs)
    }

    /// Notes the end of the update. One whose library is open in the app now, or no longer kept, is stopped.
    private func tendUpdate() {
        guard let now = running else { return }
        if let library = libraries[now.id], !isInApp(library) {
            guard now.programs.wait(for: now.process, until: .now) != nil else { return }
        } else {
            Self.stopChild()
            changes.note(now.id)
        }
        Self.child.withLock { $0 = nil }
        running = nil
    }

    static func stopChild() {
        guard let process = child.withLock({ child in
            defer { child = nil }
            return child
        }) else { return }
        kill(process, SIGTERM)
        let programs = HelperProgram(environment: [:])
        if programs.wait(for: process, until: .now + .seconds(stopSeconds)) == nil { programs.stop(process) }
    }

    /// The reader of pictures is the one beside this program, wherever the app is now.
    private func environment(_ record: BackgroundUpdates.Record) -> [String: String] {
        let reader = program.parent / "zetesis-ocr"
        let mine = ["HOME": person, "LANG": "en_US.UTF-8"].merging(reader.exists ? ["ZETESIS_OCR": reader.text] : [:]) { $1 }
        return record.allowed.merging(mine) { $1 }
    }

    /// This program's own file. Not from Bundle, which inside the app answers with the app's.
    static func ownProgram() throws -> PosixPath {
        var path = [UInt8](repeating: 0, count: Int(4 * MAXPATHLEN))
        let length = proc_pidpath(getpid(), &path, UInt32(path.count))
        guard length > 0 else { throw FileError(PosixPath("zetesis-engine")) }
        return PosixPath(String(decoding: path.prefix(Int(length)), as: UTF8.self))
    }
}
