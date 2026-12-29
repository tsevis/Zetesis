import Foundation
import Synchronization

/// The Python engine, copied from the app bundle to Application Support so the LaunchAgent keeps a
/// stable path when the app is moved or updated.
enum EngineInstall {
    struct Missing: LocalizedError {
        let errorDescription: String?
    }

    static let folder = LibraryLocation.supportFolder.appending(path: "Engine", directoryHint: .isDirectory)
    /// The Python inside the app comes first, so a Mac with nothing installed can read books.
    private static let bundledPython = Bundle.main.resourceURL?.appending(path: "Python/bin/python3").absoluteURL.path(percentEncoded: false)
    private static let pythonCandidates = [bundledPython].compactMap(\.self) + ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
    private static let toolPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

    /// A program the engine would find (poppler, djvulibre, Tesseract).
    static func hasTool(_ name: String) -> Bool {
        toolPath.split(separator: ":").contains { FileManager.default.isExecutableFile(atPath: "\($0)/\(name)") }
    }

    /// The installed engine, once copied in this launch.
    private static let installed = Mutex<URL?>(nil)

    /// The engine inside the app.
    static func bundled() throws -> URL {
        guard let bundled = Bundle.main.url(forResource: "Engine", withExtension: nil) else {
            throw Missing(errorDescription: String(localized: "The indexing engine is missing from the app."))
        }
        return bundled
    }

    /// Copies the bundled engine over the installed one, once per launch, and returns its folder. Once more when what is
    /// there is no longer it: another version of Zetesis, opened meanwhile, puts its own there.
    /// Serialised: two topic changes at once used to race on Engine.new and fail one of them.
    static func prepare() throws -> URL {
        try installed.withLock { done in
            if let done, let own = try? bundled(), FileManager.default.contentsEqual(atPath: own.path, andPath: done.path) { return done }
            let url = try install()
            done = url
            return url
        }
    }

    private static func install() throws -> URL {
        let bundled = try bundled(), fm = FileManager.default
        try fm.createDirectory(at: LibraryLocation.supportFolder, withIntermediateDirectories: true)
        let staging = LibraryLocation.supportFolder.appending(path: "Engine.new", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        try fm.copyItem(at: bundled, to: staging)
        if fm.fileExists(atPath: folder.path) {
            _ = try fm.replaceItemAt(folder, withItemAt: staging)
        } else {
            try fm.moveItem(at: staging, to: folder)
        }
        return folder
    }

    /// The first Python 3.10 or later found in the usual places, looked for once per launch.
    static func python() throws -> URL {
        try foundPython.withLock { found in
            if let found { return found }
            let url = try findPython()
            found = url
            return url
        }
    }

    private static let foundPython = Mutex<URL?>(nil)
    /// Apple's /usr/bin/python3 is a stub until the developer tools are installed: running it then
    /// opens the tools' install dialog instead of answering.
    private static let applePython = "/usr/bin/python3"

    private static func findPython() throws -> URL {
        // -B: a cache file written beside the Python inside the app would break the app's signature.
        for path in pythonCandidates where FileManager.default.isExecutableFile(atPath: path) {
            if path == applePython && !developerToolsInstalled() { continue }
            if exitStatus(path, ["-B", "-c", "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)"]) == 0 {
                return URL(filePath: path)
            }
        }
        throw Missing(errorDescription: String(localized: "Python 3.10 or later is needed (for example: brew install python)."))
    }

    /// `xcode-select -p` names the developer folder, and fails when there is none; it never asks to install.
    private static func developerToolsInstalled() -> Bool {
        exitStatus("/usr/bin/xcode-select", ["-p"]) == 0
    }

    private static func exitStatus(_ path: String, _ arguments: [String]) -> Int32? {
        let check = Process()
        check.executableURL = URL(filePath: path)
        check.arguments = arguments
        check.standardOutput = FileHandle.nullDevice
        check.standardError = FileHandle.nullDevice
        guard (try? check.run()) != nil else { return nil }
        check.waitUntilExit()
        return check.terminationStatus
    }

    static func environment(library: URL) -> [String: String] {
        var env = ["PATH": toolPath, "HOME": NSHomeDirectory(), "ZETESIS_LIBRARY": library.path(percentEncoded: false),
                   "PYTHONDONTWRITEBYTECODE": "1", "LANG": "en_US.UTF-8",
                   "ZETESIS_TOPIC_FOLDERS": LibraryLocation.keepsTopicFolders(in: library) ? "1" : "0"]
        if let folders = try? JSONEncoder().encode(LibraryFolders.load(for: library)) {
            env["ZETESIS_FOLDERS"] = String(decoding: folders, as: UTF8.self)
        }
        // The text-recognition helper built into the app (OCRTool), for scanned books.
        if let ocr = Bundle.main.url(forAuxiliaryExecutable: "zetesis-ocr") {
            // The bundle answers with a URL relative to its folder, and macOS 15 gives only that part as the path.
            env["ZETESIS_OCR"] = ocr.absoluteURL.path(percentEncoded: false)
        }
        // Sorting books by topic needs the model too, and takes minutes; describing every page takes hours
        // and waits for the switch in Settings.
        if let tools = EmbeddingTools.find() {
            if EmbeddingTools.isPrepared { env["ZETESIS_SEMANTIC"] = "1" }
            env["ZETESIS_LLAMA_SERVER"] = tools.server.path(percentEncoded: false)
            env["ZETESIS_EMBED_MODEL"] = tools.model.path(percentEncoded: false)
        }
        return env
    }
}
