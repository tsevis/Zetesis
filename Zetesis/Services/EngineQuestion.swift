import Foundation

/// Asks an engine script something: JSON in, JSON out.
enum EngineQuestion {
    static func ask<Question: Encodable & Sendable, Answer: Decodable & Sendable>(
        _ script: String, _ question: Question, library: URL, as answer: Answer.Type
    ) async throws -> Answer {
        // The app's own engine, not the installed one: another version of Zetesis may have put its own there since.
        let engine = try EngineInstall.bundled(), python = try EngineInstall.python()
        let folder = FileManager.default.temporaryDirectory.appending(path: "zetesis-ask-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // Files, not pipes: a full pipe that nobody empties would hold the script for ever.
        let input = folder.appending(path: "in.json"), output = folder.appending(path: "out.json")
        try JSONEncoder().encode(question).write(to: input)
        try Data().write(to: output)
        let process = Process()
        process.executableURL = python
        process.arguments = [engine.appending(path: script).path]
        process.environment = EngineInstall.environment(library: library)
        process.currentDirectoryURL = engine
        process.standardInput = try FileHandle(forReadingFrom: input)
        process.standardOutput = try FileHandle(forWritingTo: output)
        let running = Running(process)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { finished in
                    if finished.terminationStatus == 0 { continuation.resume() } else {
                        continuation.resume(throwing: EngineInstall.Missing(
                            errorDescription: String(localized: "Your books could not be asked (code \(finished.terminationStatus)).")))
                    }
                }
                do { try process.run() } catch { continuation.resume(throwing: error) }
            }
        } onCancel: { running.stop() }
        try Task.checkCancellation()
        return try JSONDecoder().decode(Answer.self, from: Data(contentsOf: output))
    }

    private struct Running: @unchecked Sendable {
        private let process: Process
        init(_ process: Process) { self.process = process }
        func stop() { if process.isRunning { process.terminate() } }
    }
}
