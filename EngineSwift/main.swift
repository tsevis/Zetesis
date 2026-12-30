import Foundation

// zetesis-engine <job>
//
//   set-topic, noted       what the job is about comes as JSON on standard input: a renamed topic can move more
//                          books than a command line holds
//   inventory, text, index the steps of an update; --full looks at everything afresh
//
// Where the library is comes from the environment (EngineHome).

private let input = { FileHandle.standardInput.readDataToEndOfFile() }

/// Runs a step of an update, unless another update runs: that one will find what there is to do.
private func updating(_ home: EngineHome, _ step: () throws -> Void) throws {
    try home.supportFolder.makeFolder()
    if try !FileLock.unlessHeld(home.updateLock, step) { say("@busy") }
}

private let jobs: [String: (EngineHome, Bool) throws -> Void] = [
    "set-topic": { home, _ in try SetTopic.run(input(), home: home) },
    "noted": { home, _ in try Noted.run(input(), home: home) },
    "inventory": { home, full in
        try updating(home) { say(try LibraryScan.refresh(home: home, full: full) ? "changed" : "no change") }
    },
    "text": { home, _ in try updating(home) { _ = try TextReading.run(home: home) } },
    "index": { home, full in
        try updating(home) { complain("\(try IndexBuild.run(home: home, full: full)) books written in the index") }
    },
]

/// What the update answers when the library is not where it was (UNREACHABLE_EXIT in Engine/update.py).
private let unreachable: Int32 = 75
private let arguments = CommandLine.arguments.dropFirst(), full = "--full"

guard let name = arguments.first, let job = jobs[name], arguments.dropFirst().allSatisfy({ $0 == full }) else {
    complain("one job is needed, of: \(jobs.keys.sorted().joined(separator: ", "))")
    exit(EX_USAGE)
}
signal(SIGPIPE, SIG_IGN)  // the app may quit while the engine works for it
private let stopping = Running.stopWithEngine()
do {
    try job(EngineHome(environment: ProcessInfo.processInfo.environment), arguments.contains(full))
} catch {
    complain(error.localizedDescription)
    exit(error is LibraryUnreachable ? unreachable : EXIT_FAILURE)
}
