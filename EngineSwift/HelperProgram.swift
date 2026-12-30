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

    /// What came of a command: status is nil when it was stopped, out of time or past the limit (isCut).
    struct Outcome {
        let said: Data, errors: String, status: Int32?, isCut: Bool
    }

    /// What the command prints, or its first limit bytes: then the command is stopped. With check, an error when it
    /// fails; otherwise what a failing one printed is good enough.
    func output(_ command: [String], timeout: Double, limit: Int = maxOutput, check: Bool = false) throws -> Data {
        let outcome = try run(command, timeout: timeout, limit: limit), name = command.first ?? ""
        if outcome.isCut { return outcome.said }
        guard let status = outcome.status else { throw TooSlow(name: name, seconds: timeout) }
        if check, status != 0 { throw Failed(name: name, status: status) }
        return outcome.said
    }

    /// Runs the command to its end, or for so long. keepsErrors: what it writes of its troubles is kept too.
    func run(_ command: [String], timeout: Double, limit: Int = maxOutput, keepsErrors: Bool = false) throws -> Outcome {
        var said = try Outlet(limit: limit), errors = keepsErrors ? try Outlet(limit: Self.chunk) : nil
        defer {
            said.close()
            errors?.close()
        }
        let process = try start(command, output: said.input, errors: errors?.input)
        said.closeInput()
        errors?.closeInput()
        defer { Running.remove(process) }
        let deadline = ContinuousClock.now + .seconds(timeout)
        while !(said.isOver && errors?.isOver != false), said.data.count < limit, ContinuousClock.now < deadline {
            var waiting = [said, errors].compactMap { $0 }.map { pollfd(fd: $0.isOver ? -1 : $0.output, events: Int16(POLLIN), revents: 0) }
            guard poll(&waiting, nfds_t(waiting.count), Self.waitMilliseconds) > 0 else { continue }
            if waiting[0].revents != 0 { said.read() }
            if waiting.count > 1, waiting[1].revents != 0 { errors?.read() }
        }
        // The engine is ending, and what was read so far is not the book: this thread ends with it, and nothing records it.
        while Running.isStopping { sleep(1) }
        let isCut = said.data.count == limit
        // A program may close its output and go on.
        let status = isCut || !said.isOver ? nil : wait(for: process, until: deadline)
        while Running.isStopping { sleep(1) }
        if status == nil { stop(process) }
        return Outcome(said: said.data, errors: String(decoding: errors?.data ?? Data(), as: UTF8.self), status: status, isCut: isCut)
    }

    /// A pipe that a program writes in, and what came out of it so far, limit bytes at most.
    private struct Outlet {
        let limit: Int, output: Int32
        private(set) var input: Int32, data = Data(), isOver = false

        init(limit: Int) throws {
            var ends: [Int32] = [0, 0]
            guard pipe(&ends) == 0 else { throw FileError(PosixPath("pipe")) }
            (self.limit, output, input) = (limit, ends[0], ends[1])
        }

        mutating func closeInput() {
            if input >= 0 { Darwin.close(input) }
            input = -1
        }

        mutating func close() {
            closeInput()
            Darwin.close(output)
        }

        mutating func read() {
            var buffer = [UInt8](repeating: 0, count: HelperProgram.chunk)
            let count = Darwin.read(output, &buffer, buffer.count)
            if count < 0 && (errno == EINTR || errno == EAGAIN) { return }
            data.append(contentsOf: buffer.prefix(min(max(count, 0), limit - data.count)))
            isOver = count <= 0
        }
    }

    /// Starts the program in a session of its own: it may be a script, and what that started holds the pipe after it.
    /// It ends with the engine, until it is taken out of Running. What it writes where nobody reads is lost.
    func start(_ command: [String], adding variables: [String: String] = [:], output: Int32? = nil, errors: Int32? = nil) throws -> pid_t {
        guard let name = command.first, let program = find(name) else { throw Missing(name: command.first ?? "") }
        var actions: posix_spawn_file_actions_t?, attributes: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)
        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        for (stream, end) in [(STDOUT_FILENO, output), (STDERR_FILENO, errors)] {
            if let end {
                posix_spawn_file_actions_adddup2(&actions, end, stream)
            } else {
                posix_spawn_file_actions_addopen(&actions, stream, "/dev/null", O_WRONLY, 0)
            }
        }
        // No file of ours goes to it, nor the pipe of another one started at the same moment.
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF))
        // The signals that the engine takes for itself (main.swift) are the program's own again.
        var signals = sigset_t()
        sigemptyset(&signals)
        for signal in [SIGPIPE] + Running.stops { sigaddset(&signals, signal) }
        posix_spawnattr_setsigdefault(&attributes, &signals)
        let arguments = command.map { strdup($0) } + [nil]
        let environment = environment.merging(variables) { $1 }.map { strdup("\($0)=\($1)") } + [nil]
        defer { (arguments + environment).forEach { free($0) } }
        var process: pid_t = 0
        let failure = posix_spawn(&process, program, &actions, &attributes, arguments, environment)
        guard failure == 0 else { throw FileError(PosixPath(program), code: failure) }
        Running.add(process)
        return process
    }

    /// The status it ended with, below zero for a signal; nil when it still runs at the deadline.
    func wait(for process: pid_t, until deadline: ContinuousClock.Instant) -> Int32? {
        var status: Int32 = 0
        while true {
            let ended = waitpid(process, &status, WNOHANG)
            if ended == process { return status & 0x7F == 0 ? status >> 8 & 0xFF : -(status & 0x7F) }
            if ended < 0 && errno != EINTR { return 0 }
            guard ContinuousClock.now < deadline else { return nil }
            usleep(1000)
        }
    }

    func stop(_ process: pid_t) {
        killpg(process, SIGKILL)
        kill(process, SIGKILL)  // it may not have its own session yet
        var status: Int32 = 0
        while waitpid(process, &status, 0) < 0 && errno == EINTR {}
    }
}

/// The programs that read books now, so that none runs on when the engine is stopped.
enum Running {
    /// The app quits, or macOS ends the watch.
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

    /// Tells the engine to stop when the program that started it is gone.
    static func stopWithParent() -> any DispatchSourceProcess {
        let parent = getppid(), source = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .global(qos: .utility))
        source.setEventHandler { kill(getpid(), SIGTERM) }
        source.resume()
        // It may have ended before anybody listened.
        if parent == 1 || getppid() != parent { kill(getpid(), SIGTERM) }
        return source
    }

    /// Ends the engine and every program it waits for, when it is told to stop.
    static func stopWithEngine(_ note: @escaping @Sendable () -> Void) -> [any DispatchSourceSignal] {
        stops.map { number in
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global(qos: .userInitiated))
            source.setEventHandler {
                let processes = state.withLock { state in
                    state.isStopping = true
                    return state.processes
                }
                for process in processes { killpg(process, SIGKILL) }
                note()
                _exit(128 + number)
            }
            // Ignored only once the source listens: a stop that came in between would be lost.
            let isListening = DispatchSemaphore(value: 0)
            source.setRegistrationHandler { isListening.signal() }
            source.resume()
            isListening.wait()
            signal(number, SIG_IGN)
            return source
        }
    }
}
