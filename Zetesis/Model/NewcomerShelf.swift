import Foundation

/// Copies files into the library, in a folder with the name of the topic they are for.
enum NewcomerShelf {
    /// Nothing that is there is written over: another file of the same name gets a number, and the same file is not copied again.
    /// - Returns: where each file is now.
    static func copy(_ files: [URL], for topic: String, into library: URL) throws -> [URL] {
        let folder = library.appending(path: folderName(topic), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try files.map { try copy($0, into: folder) }
    }

    private static func copy(_ file: URL, into folder: URL) throws -> URL {
        let manager = FileManager.default, ending = file.pathExtension, name = file.deletingPathExtension().lastPathComponent
        for number in 1... {
            let target = folder.appending(path: (number == 1 ? name : "\(name) \(number)") + (ending.isEmpty ? "" : ".\(ending)"))
            if manager.fileExists(atPath: target.path) {
                if manager.contentsEqual(atPath: file.path, andPath: target.path) { return target }
                continue
            }
            // Hidden until it is whole, so that the engine does not read half a book.
            let beside = folder.appending(path: ".\(UUID().uuidString).part")
            do {
                try manager.copyItem(at: file, to: beside)
                try manager.moveItem(at: beside, to: target)
                return target
            } catch {
                try? manager.removeItem(at: beside)
                throw error
            }
        }
        return file
    }

    /// The topic's name as a folder may have it (EngineSwift/TopicFolders.swift).
    private static func folderName(_ topic: String) -> String {
        let plain = String(topic.map { "/:".contains($0) ? "-" : $0 }.drop { $0 == "." || $0.isWhitespace }).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return plain.isEmpty ? "untitled" : plain
    }
}
