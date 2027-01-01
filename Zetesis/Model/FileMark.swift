import CryptoKit
import Foundation

/// Knows a file by what it holds: its size, and a digest of its beginning, middle and end. It is the same wherever the file
/// goes and whatever it is called, and costs little to make of a large one. The engine knows files by it too.
struct FileMark: Codable, Hashable, Sendable {
    private static let piece = 65536

    let size: Int64, digest: Data

    /// Nil for what is empty, is no file, or cannot be read. `whole`: all of it is read, for a file with nothing at its end
    /// that changes with any change before it.
    init?(of file: URL, whole: Bool = false) {
        guard let size = Self.size(of: file), size > 0, let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        var hash = SHA256()
        let starts = whole ? Array(stride(from: 0, to: size, by: Self.piece)) : Set([0, size / 2, max(0, size - Int64(Self.piece))]).sorted()
        for start in starts {
            guard (try? handle.seek(toOffset: UInt64(start))) != nil, let bytes = try? handle.read(upToCount: Self.piece) else { return nil }
            hash.update(data: bytes)
        }
        (self.size, digest) = (size, Data(hash.finalize()))
    }

    /// Only of a file: a pipe with a book's name would keep whoever opens it waiting.
    static func size(of file: URL) -> Int64? {
        var facts = stat()
        guard stat(file.path(percentEncoded: false), &facts) == 0, facts.st_mode & S_IFMT == S_IFREG else { return nil }
        return facts.st_size
    }
}
