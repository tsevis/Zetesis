import Foundation
import os

/// The private collection and its password, kept together: neither can be lost without the other.
struct PrivateVault: Codable, Equatable, Sendable {
    var password: PrivatePassword?
    var collection = PrivateCollection()
}

enum PrivateStore {
    private static let key = "privateCollection"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "private")

    static func load() -> PrivateVault {
        guard let data = UserDefaults.standard.data(forKey: key) else { return PrivateVault() }
        do {
            return try JSONDecoder().decode(PrivateVault.self, from: data)
        } catch {
            log.error("the private collection could not be read: \(error.localizedDescription, privacy: .public)")
            return PrivateVault()
        }
    }

    static func save(_ vault: PrivateVault) {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(vault), forKey: key)
        } catch {
            log.error("the private collection could not be kept: \(error.localizedDescription, privacy: .public)")
        }
    }
}
