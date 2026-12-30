import Foundation
import os

/// What a program that reads books prints, no more of it than fits: a book made to unfold without end must not fill
/// memory, nor one that is never done hold up the update (Engine/bounded.py).
struct HelperProgram: Sendable {
    struct TooSlow: LocalizedError {
        let name: String, seconds: Double
        var errorDescription: String? { "\(name) took more than \(seconds) seconds" }
    }
    struct Failed: LocalizedError {
        let name: String, status: Int32
        var errorDescription: String? { "\(name) failed with status \(status)" }
    }
    struct Missing: LocalizedError {
        let name: String
        var errorDescription: String? { "\(name) is not installed" }
    }

    /// No book's text is this long. What is past it is not read.
    static let maxOutput = 100_000_000
    private static let chunk = 1 << 16
    private static let waitMilliseconds: Int32 = 20

    let environment: [String: String]

    /// The program of this name in the folders of PATH.
    func find(_ name: String) -> String? {
        if name.contains("/") { return access(name, X_OK) == 0 ? name : nil }
        return (environment["PATH"] ?? "").split(separator: ":").map { "\($0)/\(name)" }
            .first { access($0, X_OK) == 0 && !PosixPath($0).isFolder }
    }

    /// What the command prints, or its first limit bytes: then the command is stopped. With check, an error when it
    /// fails; otherwise what a failing one printed is good enough.
    func output(_ command: [String], timeout: Double, limit: Int = maxOutput, check: Bool = false) throws -> Data {
        guard let name = command.first, let program = find(name) else { throw Missing(name: command.first ?? "") }
        let (process, pipe) = try start(program, command)
        defer { close(pipe) }
        Running.add(process)
        defer { Running.remove(process) }
        let deadline = ContinuousClock.now + .seconds(timeout)
        var said = Data(), isOver = false
        while !isOver, said.count < limit, ContinuousClock.now < deadline {
            isOver = try read(pipe, into: &said, limit: limit)
        }
        // The engine is ending, and what was read so far is not the book: this thread ends with it, and nothing records it.
        while Running.isStopping { sleep(1) }
        let isCut = said.count == limit
        // A program may close its output and go on.
        let status = isCut || !isOver ? nil : wait(for: process, until: deadline)
        while Running.isStopping { sleep(1) }
        guard let status else {
            stop(process)
            if isCut { return said }
            throw TooSlow(name: name, seconds: timeout)
        }
        if check, status != 0 { throw Failed(name: name, status: status) }
        return said
    }

    /// Starts the program in a session of its own: it may be a script, and what that started holds the pipe after it.
    private func start(_ program: String, _ command: [String]) throws -> (process: pid_t, pipe: Int32) {
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { throw FileError(PosixPath(program)) }
        defer { close(ends[1]) }
        var actions: posix_spawn_file_actions_t?, attributes: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)
        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, ends[1], STDOUT_FILENO)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
        // No file of ours goes to it, nor the pipe of another one started at the same moment.
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF))
        // The signals that the engine takes for itself (main.swift) are the program's own again.
        var signals = sigset_t()
        sigemptyset(&signals)
        for signal in [SIGPIPE] + Running.stops { sigaddset(&signals, signal) }
        posix_spawnattr_setsigdefault(&attributes, &signals)
        let arguments = command.map { strdup($0) } + [nil], variables = environment.map { strdup("\($0)=\($1)") } + [nil]
        defer { (arguments + variables).forEach { free($0) } }
        var process: pid_t = 0
        let failure = posix_spawn(&process, program, &actions, &attributes, arguments, variables)
        guard failure == 0 else {
            close(ends[0])
            throw FileError(PosixPath(program), code: failure)
        }
        return (process, ends[0])
    }

    /// Adds what the pipe holds now, after a short wait at most. True when it has ended.
    private func read(_ pipe: Int32, into said: inout Data, limit: Int) throws -> Bool {
        var waiting = pollfd(fd: pipe, events: Int16(POLLIN), revents: 0)
        guard poll(&waiting, 1, Self.waitMilliseconds) > 0 else { return false }
        var buffer = [UInt8](repeating: 0, count: min(Self.chunk, limit - said.count))
        let count = Darwin.read(pipe, &buffer, buffer.count)
        if count < 0 && (errno == EINTR || errno == EAGAIN) { return false }
        said.append(contentsOf: buffer.prefix(max(count, 0)))
        return count <= 0
    }

    /// The status it ended with; nil when it still runs at the deadline.
    private func wait(for process: pid_t, until deadline: ContinuousClock.Instant) -> Int32? {
        var status: Int32 = 0
        while true {
            let ended = waitpid(process, &status, WNOHANG)
            if ended == process { return status & 0x7F == 0 ? status >> 8 & 0xFF : status & 0x7F }
            if ended < 0 && errno != EINTR { return 0 }
            guard ContinuousClock.now < deadline else { return nil }
            usleep(1000)
        }
    }

    private func stop(_ process: pid_t) {
        killpg(process, SIGKILL)
        kill(process, SIGKILL)  // it may not have its own session yet
        var status: Int32 = 0
        while waitpid(process, &status, 0) < 0 && errno == EINTR {}
    }
}

/// The programs that read books now, so that none runs on when the engine is stopped.
enum Running {
    /// The app quits, or launchd unloads the agent.
    static let stops = [SIGTERM, SIGINT]

    private struct State { var processes: Set<pid_t> = [], isStopping = false }
    private static let state = OSAllocatedUnfairLock(initialState: State())

    static var isStopping: Bool { state.withLock(\.isStopping) }

    static func add(_ process: pid_t) {
        let isLate = state.withLock { state in
            state.processes.insert(process)
            return state.isStopping
        }
        if isLate { killpg(process, SIGKILL) }
    }

    static func remove(_ process: pid_t) { state.withLock { _ = $0.processes.remove(process) } }

    /// Ends the engine and every program it waits for, when it is told to stop.
    static func stopWithEngine() -> [any DispatchSourceSignal] {
        stops.map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global(qos: .userInitiated))
            source.setEventHandler {
                let processes = state.withLock { state in
                    state.isStopping = true
                    return state.processes
                }
                for process in processes { killpg(process, SIGKILL) }
                _exit(128 + number)
            }
            source.resume()
            return source
        }
    }
}
