import Foundation

/// The indexing engine (EngineSwift), a program of its own inside the app: updates of hours go on beside the app, and
/// macOS starts them by itself while the app is closed.
enum EngineProgram {
    struct Failed: LocalizedError {
        let errorDescription: String?
    }

    /// The jobs that look for the books in all the folders of the library.
    private static let readers = ["update", "watch"]
    private static let toolPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

    /// A program the engine would find (poppler, djvulibre, Tesseract).
    static func hasTool(_ name: String) -> Bool {
        toolPath.split(separator: ":").contains { FileManager.default.isExecutableFile(atPath: "\($0)/\(name)") }
    }

    /// The engine, ready to start on a job for this library.
    static func process(_ arguments: [String], library: URL) throws -> Process {
        guard let program = Bundle.main.url(forAuxiliaryExecutable: "zetesis-engine") else {
            throw Failed(errorDescription: String(localized: "The indexing engine is missing from the app."))
        }
        // The books of a folder it is not told of would seem to have been taken out, and their text would go.
        if readers.contains(arguments.first ?? ""), !LibraryFolders.areKnown(for: library) { throw Failed(errorDescription: DecisionStore.trouble) }
        let process = Process()
        process.executableURL = program.absoluteURL
        process.arguments = arguments
        process.environment = environment(library: library)
        return process
    }

    /// Does a job to its end. What it is about goes in as JSON; what the engine answers comes back.
    /// failure: what to tell the person, from the status the engine ended with.
    @discardableResult
    static func run(_ job: String, about question: (any Encodable & Sendable)? = nil, library: URL, stopsWhenCancelled: Bool = false,
                    failure: @escaping @Sendable (Int32) -> String) async throws -> Data {
        try await run(job, with: question.map { try JSONEncoder().encode($0) } ?? Data(), library: library, stopsWhenCancelled: stopsWhenCancelled, failure: failure)
    }

    /// The same, with what it is about as it is.
    @discardableResult
    static func run(_ job: String, with question: Data, library: URL, stopsWhenCancelled: Bool = false,
                    failure: @escaping @Sendable (Int32) -> String) async throws -> Data {
        let folder = FileManager.default.temporaryDirectory.appending(path: "zetesis-ask-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // Files, not pipes: a full pipe that nobody empties would hold the engine for ever, and writing to one whose
        // reader has died would end the app.
        let input = folder.appending(path: "in.json"), output = folder.appending(path: "out.json")
        try question.write(to: input)
        try Data().write(to: output)
        let process = try process([job], library: library)
        process.standardInput = try FileHandle(forReadingFrom: input)
        process.standardOutput = try FileHandle(forWritingTo: output)
        let running = Running(process)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { finished in
                    if finished.terminationStatus == 0 { continuation.resume() } else {
                        continuation.resume(throwing: Failed(errorDescription: failure(finished.terminationStatus)))
                    }
                }
                do { try process.run() } catch { continuation.resume(throwing: error) }
            }
        } onCancel: { if stopsWhenCancelled { running.stop() } }
        if stopsWhenCancelled { try Task.checkCancellation() }
        return try Data(contentsOf: output)
    }

    private struct Running: @unchecked Sendable {
        private let process: Process
        init(_ process: Process) { self.process = process }
        func stop() { if process.isRunning { process.terminate() } }
    }

    private static func environment(library: URL) -> [String: String] {
        var env = ["PATH": toolPath, "HOME": NSHomeDirectory(), "ZETESIS_LIBRARY": library.path(percentEncoded: false),
                   "LANG": "en_US.UTF-8", "ZETESIS_TOPIC_FOLDERS": LibraryLocation.keepsTopicFolders(in: library) ? "1" : "0"]
        if let folders = try? JSONEncoder().encode(LibraryFolders.load(for: library)) {
            env["ZETESIS_FOLDERS"] = String(decoding: folders, as: UTF8.self)
        }
        // The text-recognition helper built into the app (OCRTool), for scanned books.
        if let ocr = Bundle.main.url(forAuxiliaryExecutable: "zetesis-ocr") {
            // The bundle answers with a URL relative to its folder, and macOS 15 gives only that part as the path.
            env["ZETESIS_OCR"] = ocr.absoluteURL.path(percentEncoded: false)
        }
        // Sorting books by topic needs the model too, and takes minutes; describing every page takes hours
        // and waits for the switch in Settings.
        if let tools = EmbeddingTools.find() {
            if EmbeddingTools.isPrepared { env["ZETESIS_SEMANTIC"] = "1" }
            env["ZETESIS_LLAMA_SERVER"] = tools.server.path(percentEncoded: false)
            env["ZETESIS_EMBED_MODEL"] = tools.model.path(percentEncoded: false)
        }
        return env
    }
}
