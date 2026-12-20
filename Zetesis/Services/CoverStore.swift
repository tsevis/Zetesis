import AppKit
import CryptoKit
import Foundation
import ImageIO

/// The covers kept on this Mac for one library: a picture per book and one file with what shelves need of them.
/// They are made again whenever they are missing, so they live in Caches.
struct CoverStore: Sendable {
    let folder: URL
    /// Raised when covers are read differently, so old ones are made again.
    private static let version = 1
    private var traitsFile: URL { folder.appending(path: "covers-v\(Self.version).json") }

    init(library: URL) {
        let name = Self.digest(library.standardizedFileURL.path(percentEncoded: false))
        folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "com.tsevis.zetesis/Covers/\(name)", directoryHint: .isDirectory)
    }

    init(folder: URL) { self.folder = folder }

    /// By book key. Empty when nothing is kept yet, or the file cannot be read: the covers are then made again.
    func load() -> [String: CoverTraits] {
        guard let data = try? Data(contentsOf: traitsFile) else { return [:] }
        return (try? JSONDecoder().decode([String: CoverTraits].self, from: data)) ?? [:]
    }

    func save(_ traits: [String: CoverTraits]) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(traits).write(to: traitsFile, options: .atomic)
    }

    func keep(_ picture: Data, for key: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try picture.write(to: url(for: key), options: .atomic)
    }

    /// The kept picture, read at about `side` pixels.
    func picture(for key: String, side: Int) -> CGImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                       kCGImageSourceThumbnailMaxPixelSize: side] as [CFString: Any]
        guard let source = CGImageSourceCreateWithURL(url(for: key) as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private func url(for key: String) -> URL { folder.appending(path: Self.digest(key) + ".jpg") }

    private static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}
