import Foundation
import os

/// Keeps the private collection in the settings, and a spare of it in a file: were it lost, its books would be on the shelves.
struct PrivateStore {
    static let key = "privateCollection"
    /// Where one goes that could not be read, when a new one takes its place.
    static let unreadableKey = "privateCollectionUnreadable"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "private")

    let settings: UserDefaults
    let spare: URL

    /// Nil when there is a collection that cannot be read, nor its spare: which books are private is then not known.
    func load() -> PrivateVault? {
        let kept = settings.data(forKey: Self.key)
        if let kept, let vault = read(kept) {
            // An earlier version kept no spare.
            if !FileManager.default.fileExists(atPath: spare.path(percentEncoded: false)) { keepSpare(kept) }
            return vault
        }
        guard FileManager.default.fileExists(atPath: spare.path(percentEncoded: false)) else { return kept == nil ? PrivateVault() : nil }
        do {
            let data = try Data(contentsOf: spare)
            guard let vault = read(data) else { return nil }
            Self.log.error("the private collection was lost: its spare takes its place")
            put(data)
            return vault
        } catch {
            Self.log.error("the spare of the private collection could not be read: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func save(_ vault: PrivateVault) {
        do {
            let data = try JSONEncoder().encode(vault)
            put(data)
            keepSpare(data)
        } catch {
            Self.log.error("the private collection could not be kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func read(_ data: Data) -> PrivateVault? {
        do { return try JSONDecoder().decode(PrivateVault.self, from: data) } catch {
            Self.log.error("the private collection could not be read: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// One that cannot be read is not thrown away: another version of Zetesis may still read it.
    private func put(_ data: Data) {
        if let old = settings.data(forKey: Self.key), read(old) == nil { settings.set(old, forKey: Self.unreadableKey) }
        settings.set(data, forKey: Self.key)
    }

    private func keepSpare(_ data: Data) {
        let files = FileManager.default, path = spare.path(percentEncoded: false)
        do {
            try files.createDirectory(at: spare.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            if let old = try? Data(contentsOf: spare), read(old) == nil {
                let aside = spare.appendingPathExtension("unreadable")
                try old.write(to: aside, options: .atomic)
                try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: aside.path(percentEncoded: false))
            }
            try data.write(to: spare, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        } catch {
            Self.log.error("the spare of the private collection could not be kept: \(error.localizedDescription, privacy: .public)")
        }
    }
}
