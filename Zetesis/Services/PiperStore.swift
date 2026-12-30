import CryptoKit
import Foundation

/// The voices of Piper that are on the Mac, each in a folder of its own, and the way they come: from Hugging Face, when
/// the person asks for one, and kept only when they are to the last byte what they should be.
struct PiperStore: Sendable {
    enum Failure: LocalizedError {
        case refused(Int), notIt

        var errorDescription: String? {
            switch self {
            case .refused(let status): String(localized: "The service answered with error \(status). Try again later.")
            case .notIt: String(localized: "What came is not the voice that was asked for, so it was not kept.")
            }
        }
    }

    private static let agent = "BookWindow/1.0 (macOS)"
    private static let half = "part"
    private static let halfKept: TimeInterval = 24 * 3600
    let folder: URL

    func model(of voice: PiperVoice) -> URL { home(of: voice).appending(path: PiperVoice.model) }

    func has(_ voice: PiperVoice) -> Bool {
        voice.files.allSatisfy { file in
            let size = try? FileManager.default.attributesOfItem(atPath: home(of: voice).appending(path: file.name).path)[.size] as? Int64
            return size == file.bytes
        }
    }

    func remove(_ voice: PiperVoice) throws { try FileManager.default.removeItem(at: home(of: voice)) }

    /// Takes away what a download left half when the app was closed; a recent one may still be coming, to another Zetesis.
    func sweep() {
        let kept = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for left in kept where left.lastPathComponent.hasPrefix(".") && left.pathExtension == Self.half {
            let made = try? left.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let made, made.timeIntervalSinceNow < -Self.halfKept { try? FileManager.default.removeItem(at: left) }
        }
    }

    private func home(of voice: PiperVoice) -> URL { folder.appending(path: voice.folder, directoryHint: .isDirectory) }

    /// - Parameter told: hears which part of it came, from 0 to 1.
    func fetch(_ voice: PiperVoice, told: @escaping @Sendable (Double) -> Void) async throws {
        let setup = URLSessionConfiguration.ephemeral
        setup.httpAdditionalHeaders = ["User-Agent": Self.agent]
        (setup.httpShouldSetCookies, setup.httpCookieAcceptPolicy, setup.urlCache) = (false, .never, nil)
        let session = URLSession(configuration: setup)
        defer { session.finishTasksAndInvalidate() }
        let fm = FileManager.default, beside = folder.appending(path: ".\(UUID().uuidString).\(Self.half)", directoryHint: .isDirectory)
        try fm.createDirectory(at: beside, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: beside) }
        var before: Int64 = 0
        for file in voice.files {
            let start = before
            let (came, response) = try await session.download(from: file.address, delegate: Watch(most: file.bytes) { told(Double(start + $0) / Double(voice.size)) })
            defer { try? fm.removeItem(at: came) }
            if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { throw Failure.refused(status) }
            guard try Self.isIt(came, file) else { throw Failure.notIt }
            try fm.moveItem(at: came, to: beside.appending(path: file.name))
            before += file.bytes
        }
        try Task.checkCancellation()
        // Whole or not at all: it takes its place only now.
        let home = home(of: voice)
        if fm.fileExists(atPath: home.path) { _ = try fm.replaceItemAt(home, withItemAt: beside) } else { try fm.moveItem(at: beside, to: home) }
    }

    static func isIt(_ url: URL, _ file: PiperVoice.File) throws -> Bool {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return data.count == file.bytes && SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == file.sha256
    }

    /// Follows Hugging Face only to its own addresses, and stops a file larger than it should be.
    private final class Watch: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let most: Int64
        private let told: @Sendable (Int64) -> Void
        private var watch: NSKeyValueObservation?  // set once, before the task starts

        init(most: Int64, told: @escaping @Sendable (Int64) -> Void) { (self.most, self.told) = (most, told) }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            watch = task.observe(\.countOfBytesReceived) { [most, told] task, _ in
                // The answer that only leads elsewhere, and a compressed one, are counted too: a little more is allowed.
                if task.countOfBytesReceived > most + most / 10 + 100_000 { return task.cancel() }
                told(min(task.countOfBytesReceived, most))
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            request.url?.isSafe(on: PiperVoice.hosts) == true ? request : nil
        }
    }
}
