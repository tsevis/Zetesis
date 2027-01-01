import Foundation
import Synchronization

/// A sentence as one of Piper's voices says it.
struct PiperSpeech: Sendable {
    struct Word: Sendable {
        let range: NSRange
        let start: TimeInterval
    }

    /// A WAV file.
    let sound: Data
    let words: [Word]
}

/// Piper, a program of its own inside the app (Piper/speak.py): started at the first sentence and stopped a while after
/// the last one. It ends with the app too, whose end closes its questions.
final class PiperEngine: @unchecked Sendable {
    struct Failure: Error { let text: String }
    /// Piper's own answer that it cannot say this; it goes on with the next.
    struct Refusal: Error { let text: String }

    private static let idle: TimeInterval = 300, patience: TimeInterval = 60
    private static let mostBytes = 200_000_000, mostHead = 1_000_000

    private struct Question: Encodable { let voice: String, text: String, speed: Double }
    private struct Head: Decodable { let error: String?, rate: Int?, bytes: Int?, words: [[Double]]? }
    private struct Running { let process: Process, questions: FileHandle, answers: FileHandle }

    /// Everything below is touched on this queue alone: a question waits for the answer to the one before it.
    private let queue = DispatchQueue(label: "com.tsevis.zetesis.piper", qos: .userInitiated)
    private var running: Running?
    private var asked = 0

    /// Both the Python inside the app and Piper are there, and made for this Mac: a build without them, and a Mac with
    /// an Intel processor, offer no such voices.
    static let program: (python: URL, script: URL)? = {
        guard let inside = Bundle.main.resourceURL?.absoluteURL else { return nil }
        let python = inside.appending(path: "Python/bin/python3"), piper = inside.appending(path: "Piper")
        let isThere = FileManager.default.isExecutableFile(atPath: python.path) && Chip.runs(python) && FileManager.default.fileExists(atPath: piper.appending(path: "site/piper_tts").path)
        return isThere ? (python, piper.appending(path: "speak.py")) : nil
    }()

    func say(_ text: String, with model: URL, speed: Double) async throws -> PiperSpeech {
        // One that is no longer wanted when its turn comes is passed over, or the next would wait for all of them.
        let isUnwanted = Flag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { answer in
                queue.async {
                    answer.resume(with: Result {
                        if isUnwanted.isUp { throw CancellationError() }
                        return try self.ask(Question(voice: model.path(percentEncoded: false), text: text, speed: speed))
                    })
                }
            }
        } onCancel: { isUnwanted.raise() }
    }

    private func ask(_ question: Question) throws -> PiperSpeech {
        let piper = try start()
        asked += 1
        // One that never answers is stopped, which ends the wait below.
        let watch = DispatchWorkItem { piper.process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.patience, execute: watch)
        defer { watch.cancel(); stopWhenIdle() }
        do {
            try piper.questions.write(contentsOf: JSONEncoder().encode(question) + Data("\n".utf8))
            let head = try JSONDecoder().decode(Head.self, from: Self.line(from: piper.answers))
            if let error = head.error { throw Refusal(text: error) }
            guard let rate = head.rate, let bytes = head.bytes, (0...Self.mostBytes).contains(bytes) else { throw Failure(text: "no sound") }
            let sound = try Self.read(bytes, from: piper.answers)
            let words = (head.words ?? []).filter { $0.count == 3 }.map {
                PiperSpeech.Word(range: NSRange(location: Int($0[0]), length: Int($0[1])), start: $0[2])
            }
            return PiperSpeech(sound: WaveFile.of(sound, rate: rate), words: words)
        } catch let refusal as Refusal {
            throw refusal
        } catch {
            // Question and answer no longer match: the next sentence begins with a new one.
            stop()
            throw error
        }
    }

    private func start() throws -> Running {
        if let running, running.process.isRunning { return running }
        guard let program = Self.program else { throw Failure(text: "Piper is not in the app") }
        let process = Process(), questions = Pipe(), answers = Pipe()
        process.executableURL = program.python
        // -I and -B: nothing of the Mac's own Python, and no cache files inside the app, which would break its signature.
        process.arguments = ["-I", "-B", program.script.path(percentEncoded: false)]
        process.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "LANG": "en_US.UTF-8"]
        (process.standardInput, process.standardOutput, process.standardError) = (questions, answers, FileHandle.nullDevice)
        // Writing to one that has ended is then an error, and not the end of Zetesis.
        _ = fcntl(questions.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        let new = Running(process: process, questions: questions.fileHandleForWriting, answers: answers.fileHandleForReading)
        running = new
        return new
    }

    private func stop() {
        running?.process.terminate()
        running = nil
    }

    private func stopWhenIdle() {
        let last = asked
        queue.asyncAfter(deadline: .now() + Self.idle) { [weak self] in
            if let self, asked == last { stop() }
        }
    }

    private static func line(from handle: FileHandle) throws -> Data {
        var line = Data()
        while line.count < mostHead {
            let byte = try read(1, from: handle)
            if byte.first == UInt8(ascii: "\n") { return line }
            line.append(byte)
        }
        throw Failure(text: "no answer")
    }

    private static func read(_ count: Int, from handle: FileHandle) throws -> Data {
        var data = Data()
        while data.count < count {
            guard let more = try handle.read(upToCount: count - data.count), !more.isEmpty else { throw CocoaError(.fileReadUnknown) }
            data.append(more)
        }
        return data
    }
}

private final class Flag: Sendable {
    private let state = Mutex(false)
    var isUp: Bool { state.withLock(\.self) }
    func raise() { state.withLock { $0 = true } }
}

/// Sound as a file that macOS plays: 16 bits, one channel.
private enum WaveFile {
    static func of(_ samples: Data, rate: Int) -> Data {
        var file = Data("RIFF".utf8)
        file += number(36 + samples.count, 4)
        file += Data("WAVEfmt ".utf8)
        // The length of this part, plain samples, one channel, samples and bytes a second, bytes and bits a sample.
        for (value, bytes) in [(16, 4), (1, 2), (1, 2), (rate, 4), (rate * 2, 4), (2, 2), (16, 2)] { file += number(value, bytes) }
        file += Data("data".utf8)
        file += number(samples.count, 4)
        return file + samples
    }

    private static func number(_ value: Int, _ bytes: Int) -> Data {
        Data((0..<bytes).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) })
    }
}
