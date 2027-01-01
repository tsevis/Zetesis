import CryptoKit
import Foundation
import Synchronization

/// The door Zetesis has to the internet for books and papers (`PiperStore` fetches voices). One leads to Open Library and the Internet Archive, for the shop
/// window and the librarians' numbers of the library's books (`WindowDesk.isOnline`); another to OpenAlex and arXiv, for
/// the new shoots of the papers (`ShootDesk.isOnline`); a third to Open Library and OpenAlex, for what the person looks
/// for there (`FindDesk.isOnline`). Each has its own switch, and lets out only to its own hosts.
/// Answers and covers are kept, so nothing is asked twice.
actor OpenWeb {
    enum Failure: LocalizedError {
        case refused(Int), spent, closed, foreign, tooLarge, noPDF, notPDF

        var errorDescription: String? {
            switch self {
            case .refused(let status): String(localized: "The service answered with error \(status). Try again later.")
            case .spent: String(localized: "OpenAlex answers a certain number of questions for free each day, and today’s are used up. Try again tomorrow.")
            case .closed: String(localized: "The internet is switched off.")
            case .foreign: String(localized: "The address led to another place, so nothing was downloaded.")
            case .tooLarge: String(localized: "The answer was larger than expected, so it was not read.")
            case .noPDF: String(localized: "The Internet Archive has no PDF of this book.")
            case .notPDF: String(localized: "What came is not a PDF, so it was not kept.")
            }
        }
    }

    /// Says what asks, and nothing of who.
    private static let agent = "BookWindow/1.0 (macOS)"
    private static let patience: TimeInterval = 45
    private static let mostBytes = 8_000_000
    private static let keptFor: TimeInterval = 30 * 24 * 3600
    /// A scan of a thick book is some hundreds of megabytes.
    private static let mostScan: Int64 = 2_000_000_000
    /// A paper is much smaller, and arXiv does not say beforehand how large.
    private static let mostPaper: Int64 = 300_000_000
    static let bookHosts = ["openlibrary.org", "archive.org"], paperHosts = [OpenAlex.host, ArXiv.host],
               catalogueHosts = [OpenLibrary.host, OpenAlex.host]
    /// Too many questions.
    private static let tooMany = 429

    /// The switch, at the door itself: whatever is still on its way when it closes goes no further.
    private nonisolated let isOpen = Mutex(false)
    private let session: URLSession
    private let folder: URL
    private let hosts: [String]
    /// When Open Library may be asked again, through whichever door: it counts the questions of the whole Mac.
    private static let nextQuestion = Mutex(ContinuousClock.now)

    init(hosts: [String] = OpenWeb.bookHosts, folder: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "com.tsevis.zetesis/Window")) {
        let setup = URLSessionConfiguration.ephemeral
        setup.httpAdditionalHeaders = ["User-Agent": Self.agent, "Accept-Language": "en"]
        (setup.httpShouldSetCookies, setup.httpCookieAcceptPolicy, setup.urlCache) = (false, .never, nil)
        setup.timeoutIntervalForRequest = Self.patience
        session = URLSession(configuration: setup, delegate: Guard(hosts: hosts), delegateQueue: nil)
        (self.folder, self.hosts) = (folder, hosts)
        Self.dropOld(in: folder)
    }

    nonisolated func open() { isOpen.withLock { $0 = true } }

    /// Lets nothing more out, and stops what is out.
    nonisolated func close() {
        isOpen.withLock { $0 = false }
        session.getAllTasks { $0.forEach { $0.cancel() } }
    }

    private func checkOpen() throws {
        guard isOpen.withLock(\.self) else { throw Failure.closed }
    }

    /// Forgets an answer that could not be read, so that it is asked for again.
    func forget(_ address: URL) { try? FileManager.default.removeItem(at: folder.appending(path: Self.name(of: address))) }

    /// Forgets every answer and cover.
    func forget() { try? FileManager.default.removeItem(at: folder) }

    private static func dropOld(in folder: URL) {
        let kept = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in kept {
            let made = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let made, made.timeIntervalSinceNow < -keptFor { try? FileManager.default.removeItem(at: file) }
        }
    }

    /// An answer or a picture, from what is kept when it is recent.
    /// - Parameter isKept: false for what is kept elsewhere, or says too much of the person's own books.
    func data(at address: URL, isKept: Bool = true) async throws -> Data {
        try checkOpen()
        guard address.isSafe(on: hosts) else { throw Failure.foreign }
        let kept = folder.appending(path: Self.name(of: address))
        if isKept, let made = try? kept.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           made.timeIntervalSinceNow > -Self.keptFor, let data = try? Data(contentsOf: kept) { return data }
        try await waitForTurn(at: address)
        try checkOpen()
        let (bytes, response) = try await session.bytes(from: address)
        try Self.check(response)
        guard response.expectedContentLength <= Self.mostBytes else { throw Failure.tooLarge }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            guard data.count <= Self.mostBytes else { throw Failure.tooLarge }
        }
        try checkOpen()
        guard isKept else { return data }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: kept, options: .atomic)
        return data
    }

    private func waitForTurn(at address: URL) async throws {
        guard address.host() == OpenLibrary.host else { return }
        let turn = Self.nextQuestion.withLock { next in
            let turn = max(next, .now)
            next = turn + OpenLibrary.pause
            return turn
        }
        try await Task.sleep(until: turn)
    }

    /// The scan of a free book, which the person asked for, at the place the person chose.
    /// - Parameter told: hears which part of it came, from 0 to 1, where its size is known.
    func download(_ file: InternetArchive.File, of identifier: String, to target: URL, told: @escaping @Sendable (Double) -> Void) async throws {
        guard let address = InternetArchive.file(file, of: identifier) else { throw Failure.foreign }
        try await bring(address, bytes: file.bytes, atMost: Self.mostScan, to: target, isOwn: InternetArchive.isOwn, told: told)
    }

    /// The pages of a paper from arXiv, by its number.
    func download(paper number: String, to target: URL) async throws {
        guard let address = ArXiv.pdf(number) else { throw Failure.foreign }
        try await bring(address, bytes: nil, atMost: Self.mostPaper, to: target, isOwn: ArXiv.isOwn) { _ in }
    }

    /// - Parameter size: what the service says it is, when it says.
    private func bring(_ address: URL, bytes size: Int64?, atMost limit: Int64, to target: URL, isOwn: (URL) -> Bool, told: @escaping @Sendable (Double) -> Void) async throws {
        try checkOpen()
        guard isOwn(address) else { throw Failure.foreign }
        // The archive's word on the size may be any number; a tenth more is allowed, up to the most.
        let said = min(max(size ?? limit, 0), limit), most = min(said + said / 10, limit)
        let (came, response) = try await session.download(from: address, delegate: Guard(hosts: hosts, mostBytes: most, size: size, told: told))
        defer { try? FileManager.default.removeItem(at: came) }
        try Self.check(response)
        guard let end = response.url, isOwn(end) else { throw Failure.foreign }
        guard try Int64(came.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= most else { throw Failure.tooLarge }
        try Self.keep(came, at: target)
    }

    /// Puts what came in the place the person chose, when it is a PDF: an error page with a good answer is none.
    static func keep(_ came: URL, at target: URL) throws {
        let start = try FileHandle(forReadingFrom: came)
        defer { try? start.close() }
        guard try start.read(upToCount: 5) == Data("%PDF-".utf8) else { throw Failure.notPDF }
        // Beside its place first, so that a full disk leaves no half book, and a file that is there stays until then.
        try Task.checkCancellation()
        var beside = target.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).part")
        do {
            try FileManager.default.copyItem(at: came, to: beside)
            // macOS then treats it as what it is, a file from the internet.
            var origin = URLResourceValues()
            origin.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String]
            try beside.setResourceValues(origin)
            _ = try FileManager.default.replaceItemAt(target, withItemAt: beside)
        } catch {
            try? FileManager.default.removeItem(at: beside)
            throw error
        }
    }

    private static func check(_ response: URLResponse) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode else { return }
        guard status != tooMany || response.url?.host() != OpenAlex.host else { throw Failure.spent }
        guard (200..<300).contains(status) else { throw Failure.refused(status) }
    }

    static func name(of address: URL) -> String {
        SHA256.hash(data: Data(address.absoluteString.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// Follows the services only to their own addresses, and stops a file that does not end.
    private final class Guard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let hosts: [String]
        private let mostBytes: Int64
        private let size: Int64?
        private let told: (@Sendable (Double) -> Void)?
        private let lastPercent = Mutex(-1)
        private var watch: NSKeyValueObservation?  // set once, before the task starts

        init(hosts: [String], mostBytes: Int64 = .max, size: Int64? = nil, told: (@Sendable (Double) -> Void)? = nil) {
            (self.hosts, self.mostBytes, self.size, self.told) = (hosts, mostBytes, size, told)
        }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            guard mostBytes < .max else { return }
            watch = task.observe(\.countOfBytesReceived) { [weak self] task, _ in self?.received(task.countOfBytesReceived, by: task) }
        }

        private func received(_ bytes: Int64, by task: URLSessionTask) {
            if bytes > mostBytes { return task.cancel() }
            guard let size, size > 0, let told else { return }
            let percent = Int(min(Double(bytes) / Double(size), 1) * 100)
            // One word for each hundredth, not for each packet.
            let isNew = lastPercent.withLock { last in
                defer { last = max(last, percent) }
                return percent > last
            }
            if isNew { told(Double(percent) / 100) }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            request.url?.isSafe(on: hosts) == true ? request : nil
        }
    }
}
