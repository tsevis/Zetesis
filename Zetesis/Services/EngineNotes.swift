import Foundation

/// Tells the engine which books changed only by their notes (Engine/noted.py), so that the next update
/// does not read them again.
enum EngineNotes {
    /// A book, and the size its file had before the notes went in: the engine keeps the book's text
    /// only if that was the file it had read.
    struct Noted: Encodable, Sendable {
        let key: String
        let before: Int64
    }

    static func accept(_ noted: [Noted], library: URL) async throws {
        let engine = try EngineInstall.prepare()
        let python = try EngineInstall.python()
        // A file, not a pipe: writing to a pipe whose reader has died would end the app.
        let input = FileManager.default.temporaryDirectory.appending(path: "zetesis-noted-\(UUID().uuidString).json")
        try JSONEncoder().encode(noted).write(to: input, options: .atomic)
        defer { try? FileManager.default.removeItem(at: input) }
        let reader = try FileHandle(forReadingFrom: input)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = python
            process.arguments = [engine.appending(path: "noted.py").path]
            process.environment = EngineInstall.environment(library: library)
            process.currentDirectoryURL = engine
            process.standardInput = reader
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: EngineInstall.Missing(
                        errorDescription: String(localized: "The index was not told of the notes (code \(finished.terminationStatus)).")))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }
}
