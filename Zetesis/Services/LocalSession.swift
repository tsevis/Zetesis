import Foundation

/// For the servers that Zetesis runs on this Mac: what they are asked does not go through the proxy that the Mac may be set
/// to use, and so off the Mac.
enum LocalSession {
    static let shared: URLSession = {
        let setup = URLSessionConfiguration.ephemeral
        let ways = [kCFNetworkProxiesHTTPEnable, kCFNetworkProxiesHTTPSEnable, kCFNetworkProxiesSOCKSEnable, kCFNetworkProxiesProxyAutoConfigEnable]
        setup.connectionProxyDictionary = Dictionary(uniqueKeysWithValues: ways.map { ($0 as String, 0) })
        return URLSession(configuration: setup)
    }()
}
