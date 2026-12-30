import Foundation

/// The libraries that are kept up to date while the app is closed. macOS starts one program for all of them
/// (LaunchAgents/com.tsevis.zetesis.updates.plist, LibraryWatch), which learns of them from a file for each: what is
/// inside the app is signed, and cannot say which folders a person has.
struct BackgroundUpdates {
    /// What an update of a library is started with.
    struct Record: Codable, Equatable {
        let environment: [String: String]

        /// Whatever else is in the file, only this holds.
        var allowed: [String: String] {
            environment.filter { BackgroundUpdates.passedOn.contains($0.key) && !$0.value.isEmpty }
                .merging(["PATH": BackgroundUpdates.toolPath]) { $1 }
        }
    }

    private static let timeout = 60.0, letGoSeconds = 3.0
    private static let toolPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
    /// The choices the app made for this run, which hold for those updates too.
    private static let passedOn = ["ZETESIS_LIBRARY", "ZETESIS_FOLDERS", "ZETESIS_TOPIC_FOLDERS", "ZETESIS_OCR", "ZETESIS_SEMANTIC",
                                   "ZETESIS_LLAMA_SERVER", "ZETESIS_EMBED_MODEL"]
    /// The agents of versions up to 1.15.0, one for each library.
    private static let oldFamily = "com.tsevis.zetesis.update."

    let home: EngineHome
    private var folder: PosixPath { Self.folder(in: home.supportFolder) }

    static func folder(in support: PosixPath) -> PosixPath { support / "Updates" }

    // MARK: On and off

    /// Notes the library, and those that the older agents kept. The watch ends an update it may be running: the
    /// app, in which the library is open, makes its own.
    func switchOn() throws {
        try folder.makeOwnFolder()
        guard chmod(folder.text, 0o700) == 0 else { throw FileError(folder) }
        for agent in try oldAgents() {
            guard let old = NSDictionary(contentsOfFile: agent.file.text)?["EnvironmentVariables"] as? [String: String],
                  let theirs = try? EngineHome(environment: old.merging(["HOME": home.environment["HOME"] ?? NSHomeDirectory()]) { $1 }),
                  theirs.libraryID != home.libraryID, try file(theirs).isMissing() else { continue }
            try note(theirs, old)
        }
        try note(home, home.environment.merging(["ZETESIS_LIBRARY": home.library.text]) { $1 })
        waitUntilLetGo()
    }

    /// No library is kept up to date any more, neither by the watch nor by an older agent.
    func switchOff() throws {
        try removeOldAgents()
        if try !folder.isMissing() { try FileManager.default.removeItem(atPath: folder.text) }
    }

    private func file(_ home: EngineHome) -> PosixPath { folder / "\(home.libraryID).json" }

    private func note(_ library: EngineHome, _ environment: [String: String]) throws {
        try SafeWrite.write(JSONEncoder().encode(Record(environment: Record(environment: environment).allowed)), to: file(library))
    }

    private func waitUntilLetGo() {
        let deadline = ContinuousClock.now + .seconds(Self.letGoSeconds)
        while ContinuousClock.now < deadline, (try? FileLock.unlessHeld(home.updateLock, {})) == false { usleep(100_000) }
    }

    // MARK: The agents of older versions

    private func oldAgents() throws -> [(label: String, file: PosixPath)] {
        guard try !home.launchAgents.isMissing() else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: home.launchAgents.text).sorted()
            .filter { $0.hasPrefix(Self.oldFamily) && $0.hasSuffix(".plist") }
            .map { (String($0.dropLast(".plist".count)), home.launchAgents / $0) }
    }

    /// Once the watch is on: until then they go on as before.
    func removeOldAgents() throws {
        for agent in try oldAgents() {
            _ = try home.programs.run(["launchctl", "bootout", "gui/\(getuid())/\(agent.label)"], timeout: Self.timeout)
            try FileManager.default.removeItem(atPath: agent.file.text)
        }
    }
}
