import Foundation

// zetesis-engine <job>
//
//   set-topic, noted       what the job is about comes as JSON on standard input: a renamed topic can move more
//                          books than a command line holds
//   update                 all the steps of an update; waits for copies to settle, unless --now;
//                          --check looks the index through first; --watched ends with who started it
//   keep, copies, go-back  copies of the topics and of the app's choices, which come on standard input: makes one,
//                          lists them, puts one back
//   watch, unwatch         the library is kept up to date while the app is closed; none is any more
//   retire-agents          the agents of older versions, which did that, are removed
//   keep-watch             what macOS runs for it; needs no library
//   vouch, catalogue       which books the library names, and what to ask a catalogue of the internet: the question
//                          comes on standard input and the answer goes to standard output, both as JSON
//   moved                  where books went that are not where they were, by their keys: both as JSON, in the same way
//   inventory, text, classify, index, topic-folders, papers, books, report, scans, garbled, meaning
//                          one step of it; --full looks at everything afresh
//
// Where the library is comes from the environment (EngineHome).

private let input = { FileHandle.standardInput.readDataToEndOfFile() }

private struct Options {
    let isFull: Bool, isNow: Bool, checksIndex: Bool
}

/// Runs a step of an update, unless another update runs: that one will find what there is to do.
private func updating(_ home: EngineHome, _ step: () throws -> Void) throws {
    try home.supportFolder.makeFolder()
    if try !FileLock.unlessHeld(home.updateLock, step) { say("@busy") }
}

private let jobs: [String: (EngineHome, Options) throws -> Void] = [
    "set-topic": { home, _ in try SetTopic.run(input(), home: home) },
    "noted": { home, _ in try Noted.run(input(), home: home) },
    "inventory": { home, options in
        try updating(home) { say(try LibraryScan.refresh(home: home, full: options.isFull) ? "changed" : "no change") }
    },
    "text": { home, _ in try updating(home) { _ = try TextReading.run(home: home) } },
    "index": { home, options in
        try updating(home) { complain("\(try IndexBuild.run(home: home, full: options.isFull)) books written in the index") }
    },
    "classify": { home, _ in try updating(home) { try TopicGuess(home: home).sortNewBooks() } },
    "topic-folders": { home, _ in try updating(home) { _ = try TopicFolders(home: home).fill() } },
    "papers": { home, _ in try updating(home) { _ = try Papers(home: home).make() } },
    "books": { home, _ in
        try updating(home) {
            _ = try BookVectors(home: home).refreshAll { false }
            complain("\(try TopicGuess(home: home).reconsider()) books moved to another topic")
        }
    },
    "report": { home, _ in try updating(home) { _ = try LibraryReport(home: home).make() } },
    "vouch": { home, _ in
        guard let answer = try Vouching.answer(input(), home: home) else { exit(EXIT_FAILURE) }
        try FileHandle.standardOutput.write(contentsOf: answer)
    },
    "catalogue": { home, _ in try FileHandle.standardOutput.write(contentsOf: try Catalogue.step(input(), home: home)) },
    "moved": { home, _ in try FileHandle.standardOutput.write(contentsOf: try MovedBooks.answer(input(), home: home)) },
    "scans": { home, _ in try updating(home) { try ScanRecognition(home: home)?.run(shouldStop: { false }, onBook: {}) } },
    "garbled": { home, _ in try updating(home) { try PageMending(home: home)?.run(shouldStop: { false }, onBook: {}) } },
    "meaning": { home, _ in try updating(home) { try PageMeaning(home: home).run { false } } },
    "keep": { home, _ in try SafetyCopies(home: home).keep(choices: input()) },
    "copies": { home, _ in try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(try SafetyCopies(home: home).list())) },
    "go-back": { home, _ in
        let asked = try JSONDecoder().decode(SafetyCopies.Return.self, from: input())
        try FileHandle.standardOutput.write(contentsOf: try SafetyCopies(home: home).goBack(asked))
    },
    "watch": { home, _ in try BackgroundUpdates(home: home).switchOn() },
    "unwatch": { home, _ in try BackgroundUpdates(home: home).switchOff() },
    "retire-agents": { home, _ in try BackgroundUpdates(home: home).removeOldAgents() },
    "update": { home, options in
        let status = try UpdateLoop(home: home).run(now: options.isNow, full: options.isFull, checksIndex: options.checksIndex)
        if status != EXIT_SUCCESS { exit(status) }
    },
]

private let arguments = CommandLine.arguments.dropFirst(), full = "--full", now = "--now", check = "--check", watched = "--watched"

if arguments.first == "keep-watch" {
    let stopping = Running.stopWithEngine { LibraryWatch.stopChild() }
    do {
        try withExtendedLifetime(stopping) { try LibraryWatch(person: NSHomeDirectory(), program: LibraryWatch.ownProgram()).run() }
        exit(EXIT_SUCCESS)
    } catch {
        complain(error.localizedDescription)
        exit(EXIT_FAILURE)
    }
}

guard let name = arguments.first, let job = jobs[name], arguments.dropFirst().allSatisfy({ [full, now, check, watched].contains($0) }) else {
    complain("one job is needed, of: \((jobs.keys + ["keep-watch"]).sorted().joined(separator: ", "))")
    exit(EX_USAGE)
}
signal(SIGPIPE, SIG_IGN)  // the app may quit while the engine works for it
do {
    let home = try EngineHome(environment: ProcessInfo.processInfo.environment)
    let stopping = Running.stopWithEngine {
        if name == "update" { Journal(home: home).note("stopped: the app quit or background updates were switched off") }
    }
    let parent = arguments.contains(watched) ? Running.stopWithParent() : nil
    try withExtendedLifetime((stopping, parent)) { try job(home, Options(isFull: arguments.contains(full), isNow: arguments.contains(now), checksIndex: arguments.contains(check))) }
} catch {
    complain(error.localizedDescription)
    exit(UpdateLoop.status(after: error))
}
