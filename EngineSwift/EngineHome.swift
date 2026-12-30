import CryptoKit
import Foundation

/// Where the library, its working data and its index live, from what the app says in the environment. The same
/// places as Engine/config.py, whose words on each of them hold here too: both engines share the files.
struct EngineHome: Sendable {
    struct NoLibrary: LocalizedError {
        var errorDescription: String? { "ZETESIS_LIBRARY is not set: the path of the library folder is needed." }
    }

    private static let legacyDataName = "_SEARCH"
    private static let idLength = 12

    let environment: [String: String]
    let library: PosixPath
    let folders: LibraryPlaces
    let libraryID: String
    let supportFolder: PosixPath
    let dataFolder: PosixPath

    var data: String { dataFolder.text }
    var textFolder: PosixPath { dataFolder / "text" }
    var inventory: PosixPath { dataFolder / "inventory.json" }
    var topics: PosixPath { dataFolder / "topics.json" }
    var metadata: PosixPath { dataFolder / "metadata.json" }
    var folderListings: PosixPath { dataFolder / "dirs.json" }
    var addedFolderNames: PosixPath { dataFolder / "folders.json" }
    var readingLog: PosixPath { dataFolder / "extract.log" }
    var programs: HelperProgram { HelperProgram(environment: environment) }
    /// The app's own reader of PDFs, for a Mac without poppler.
    var ocrTool: String? { environment["ZETESIS_OCR"].flatMap { $0.isEmpty ? nil : $0 } }
    /// Names the index file in use. A full rebuild writes a new file and moves the pointer, so a reader holding the old
    /// file open never shares its WAL with the new one.
    var pointer: PosixPath { supportFolder / "\(libraryID).json" }
    /// An index at a fixed place, whatever the pointer says.
    var fixedIndex: PosixPath? { environment["ZETESIS_DB"].flatMap { $0.isEmpty ? nil : PosixPath($0) } }
    /// Held for as long as an update runs, by either engine: two at once would write each other's files.
    var updateLock: PosixPath { supportFolder / "\(libraryID).lock" }
    /// Held only while topics.json is read and rewritten, so setting a topic never waits for an update.
    var topicsLock: PosixPath { supportFolder / "\(libraryID).topics.lock" }

    init(environment: [String: String]) throws {
        self.environment = environment
        guard let named = environment["ZETESIS_LIBRARY"], !named.isEmpty else { throw NoLibrary() }
        let person = PosixPath(environment["HOME"] ?? NSHomeDirectory())
        library = Self.expanded(PosixPath(named), person: person).resolved()
        folders = try LibraryPlaces(library: library, added: environment["ZETESIS_FOLDERS"])
        libraryID = String(Insecure.SHA1.hex(of: library.text).prefix(Self.idLength))
        supportFolder = person / "Library/Application Support/Zetesis"
        dataFolder = try Self.dataFolder(of: library, support: supportFolder, id: libraryID)
    }

    private static func expanded(_ path: PosixPath, person: PosixPath) -> PosixPath {
        guard !path.isAbsolute, path.parts.first == "~" else { return path }
        return PosixPath(isAbsolute: person.isAbsolute, parts: person.parts + path.parts.dropFirst())
    }

    /// The person's own folder, unless an earlier version on this Mac kept the data in the library (_SEARCH) and
    /// still does. One that arrives with a library was made by somebody else, and would decide which files the
    /// engine reads and writes: it is left alone.
    private static func dataFolder(of library: PosixPath, support: PosixPath, id: String) throws -> PosixPath {
        let own = support / id, legacy = library / legacyDataName
        guard legacy.isFolder, !legacy.isLink, try own.isMissing() else { return own }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: support.text)) ?? []
        let isIndexedHere = (support / "\(id).json").exists || names.contains { $0.hasPrefix("\(id)-") && $0.hasSuffix(".db") }
        return isIndexedHere ? legacy : own
    }
}

extension Insecure.SHA1 {
    static func hex(of text: String) -> String {
        hash(data: Data(text.utf8)).map { ($0 < 0x10 ? "0" : "") + String($0, radix: 16) }.joined()
    }
}
