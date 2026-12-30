import Foundation

/// Says which library is open in the app, for as long as the app runs, however it ends: meanwhile the updates that macOS
/// starts leave it to the app (EngineSwift/LibraryWatch.swift), which shows new books from its own updates only.
@MainActor
enum OpenLibraryLock {
    private static let tries = 10
    private static var file: FileHandle?

    static func hold(_ library: URL) {
        do {
            let file = try file ?? take()
            Self.file = file
            try file.truncate(atOffset: 0)
            try file.write(contentsOf: Data(library.path(percentEncoded: false).utf8))
        } catch {
            // Another Zetesis has it. Both may then update the library, one after the other.
        }
    }

    private static func take() throws -> FileHandle {
        try FileManager.default.createDirectory(at: LibraryLocation.supportFolder, withIntermediateDirectories: true)
        let path = LibraryLocation.supportFolder.appending(path: "app.lock").path(percentEncoded: false)
        let file = open(path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard file >= 0 else { throw CocoaError(.fileWriteUnknown) }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        // The watch takes it for an instant, to see whether it is held.
        for _ in 0..<tries {
            if flock(file, LOCK_EX | LOCK_NB) == 0 { return handle }
            usleep(10_000)
        }
        throw CocoaError(.fileLocking)
    }
}
