import XCTest

final class ListenerTests: XCTestCase {
    /// The question "is it our llama-server on this port?" is worth asking only if the answer is yes for the
    /// process that listens there and no for every other case.
    func testAProcessIsFoundOnlyOnAPortItListensOn() throws {
        let made = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(made) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let isBound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(made, $0, length) == 0 && getsockname(made, $0, &length) == 0 }
        }
        XCTAssertTrue(made >= 0 && isBound)
        let port = Int(UInt16(bigEndian: address.sin_port))
        XCTAssertFalse(Listener.isListening(getpid(), on: port))
        XCTAssertEqual(listen(made, 1), 0)
        XCTAssertTrue(Listener.isListening(getpid(), on: port))
        XCTAssertFalse(Listener.isListening(getpid(), on: 1) || Listener.isListening(1, on: port))
    }
}
