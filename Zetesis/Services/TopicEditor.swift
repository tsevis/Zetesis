import Foundation

/// Moves books between topics through the engine (Engine/set_topic.py), which waits for any update in
/// progress, so the app and the engine never write topics.json at the same time.
enum TopicEditor {
    static func apply(_ moves: [TopicMove], library: URL) async throws {
        let engine = try EngineInstall.prepare()
        let python = try EngineInstall.python()
        // A file, not a pipe: writing to a pipe whose reader has died would end the app.
        let input = FileManager.default.temporaryDirectory.appending(path: "zetesis-moves-\(UUID().uuidString).json")
        try JSONEncoder().encode(moves).write(to: input, options: .atomic)
        defer { try? FileManager.default.removeItem(at: input) }
        let reader = try FileHandle(forReadingFrom: input)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = python
            process.arguments = [engine.appending(path: "set_topic.py").path]
            process.environment = EngineInstall.environment(library: library)
            process.currentDirectoryURL = engine
            process.standardInput = reader
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: EngineInstall.Missing(
                        errorDescription: String(localized: "The topic was not changed (code \(finished.terminationStatus)).")))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }
}
