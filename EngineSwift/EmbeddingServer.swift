import Foundation

/// llama.cpp's llama-server with the model bge-m3, on 127.0.0.1 behind a random key, for as long as it is kept
/// (Server in Engine/embed.py).
final class EmbeddingServer {
    struct Trouble: LocalizedError { let errorDescription: String? }

    static let dimensions = 1024
    private static let context = 32768, slots = 8, startSeconds = 120.0, requestSeconds = 300.0, stopSeconds = 10.0, listSeconds = 10.0
    /// Names the server, so that one left behind by an engine that was killed can be found.
    private static let alias = "zetesis-engine"

    private let programs: HelperProgram, process: pid_t, port: UInt16, key: String
    private let session: URLSession
    private var hasEnded = false

    init(server: String, model: String, programs: HelperProgram) throws {
        self.programs = programs
        port = try Self.freePort()
        key = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        let quiet = URLSessionConfiguration.ephemeral
        // It is on this Mac: nothing for it goes through the proxy that the Mac may be set to use.
        quiet.connectionProxyDictionary = [kCFNetworkProxiesHTTPEnable as String: 0, kCFNetworkProxiesHTTPSEnable as String: 0,
                                           kCFNetworkProxiesSOCKSEnable as String: 0, kCFNetworkProxiesProxyAutoConfigEnable as String: 0]
        session = URLSession(configuration: quiet, delegate: NoRedirects(), delegateQueue: nil)
        // The key goes in the environment: every user of the Mac can see what a program was started with.
        process = try programs.start([server, "-m", model, "--embedding", "--pooling", "cls", "--host", "127.0.0.1", "--port", "\(port)",
                                      "-c", "\(Self.context)", "-np", "\(Self.slots)", "-b", "8192", "-ub", "8192", "-ngl", "99", "--alias", Self.alias],
                                     adding: ["LLAMA_API_KEY": key])
        do {
            try waitUntilReady()
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    func stop() {
        session.invalidateAndCancel()
        guard isAlive else { return }
        kill(process, SIGTERM)
        if programs.wait(for: process, until: .now + .seconds(Self.stopSeconds)) == nil { programs.stop(process) }
        ended()
    }

    private func ended() {
        hasEnded = true
        Running.remove(process)
    }

    var isAlive: Bool {
        if !hasEnded, programs.wait(for: process, until: .now) != nil { ended() }
        return !hasEnded
    }

    private func waitUntilReady() throws {
        let deadline = ContinuousClock.now + .seconds(Self.startSeconds)
        while ContinuousClock.now < deadline {
            guard isAlive else { throw Trouble(errorDescription: "llama-server ended before it was ready") }
            guard (try? answer(URLRequest(url: address("health"), timeoutInterval: 2))) != nil else {
                usleep(500_000)
                continue
            }
            // Whatever said that it is ready must be the server started here: the port was free, not ours.
            guard try isListening() else { throw Trouble(errorDescription: "another program answered on the port of llama-server") }
            return
        }
        throw Trouble(errorDescription: "llama-server did not start within \(Int(Self.startSeconds))s")
    }

    private func isListening() throws -> Bool {
        let command = ["/usr/sbin/lsof", "-nP", "-a", "-p", "\(process)", "-iTCP:\(port)", "-sTCP:LISTEN", "-Fn"]
        let found = try programs.run(command, timeout: Self.listSeconds)
        guard let status = found.status else { throw Trouble(errorDescription: "could not learn who listens on the port of llama-server") }
        return status == 0 && String(decoding: found.said, as: UTF8.self).contains(":\(port)\n")
    }

    /// Stops a server left behind by an engine that was killed: its parent is then launchd.
    static func stopOrphans(_ programs: HelperProgram) {
        _ = try? programs.output(["/usr/bin/pkill", "-P", "1", "-f", "alias \(alias)"], timeout: listSeconds)
    }

    private static func freePort() throws -> UInt16 {
        let end = socket(AF_INET, SOCK_STREAM, 0)
        guard end >= 0 else { throw FileError(PosixPath("socket")) }
        defer { close(end) }
        var address = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let isBound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(end, $0, size) == 0 && getsockname(end, $0, &size) == 0 }
        }
        guard isBound else { throw FileError(PosixPath("socket")) }
        return UInt16(bigEndian: address.sin_port)
    }

    // MARK: Questions

    /// A vector for each text, in their order.
    func vectors(for texts: [String]) throws -> [[Double]] {
        // Once the server has ended its port is anyone's: the key and the pages are not sent there.
        guard isAlive else { throw Trouble(errorDescription: "llama-server has stopped") }
        var request = URLRequest(url: address("v1/embeddings"), timeoutInterval: Self.requestSeconds)
        request.httpMethod = "POST"
        request.httpBody = JSONWriter.write(.object(JSONObject([("input", .strings(texts))])))
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let rows = try JSONReader.read(answer(request)).object?["data"]?.array ?? []
        let vectors = rows.map(\.object).sorted { $0?["index"]?.integer ?? 0 < $1?["index"]?.integer ?? 0 }
            .map { $0?["embedding"]?.array?.compactMap(\.number) ?? [] }
        guard vectors.count == texts.count, vectors.allSatisfy({ $0.count == Self.dimensions }) else {
            throw Trouble(errorDescription: "llama-server returned vectors of the wrong number or size")
        }
        return vectors
    }

    private func address(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(port)/\(path)")! }

    private func answer(_ request: URLRequest) throws -> Data {
        let done = DispatchSemaphore(value: 0), box = Answer()
        session.dataTask(with: request) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            box.result = if let error { .failure(error) } else if (200..<300).contains(status) { .success(data ?? Data()) } else {
                .failure(Trouble(errorDescription: "llama-server answered with status \(status)"))
            }
            done.signal()
        }.resume()
        done.wait()
        // The engine is ending and took the server with it: that is no failure to note.
        while Running.isStopping { sleep(1) }
        return try box.result.get()
    }

    /// Written once, before the semaphore that its reader waits for.
    private final class Answer: @unchecked Sendable { var result: Result<Data, any Error> = .success(Data()) }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
}
