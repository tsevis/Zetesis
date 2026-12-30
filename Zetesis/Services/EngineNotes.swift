import Foundation

/// Tells the engine which books changed only by their notes (EngineSwift/Noted.swift), so that the next update
/// does not read them again.
enum EngineNotes {
    /// A book, and the size its file had before the notes went in: the engine keeps the book's text
    /// only if that was the file it had read.
    struct Noted: Encodable, Sendable {
        let key: String
        let before: Int64
    }

    static func accept(_ noted: [Noted], library: URL) async throws {
        try await EngineProgram.run("noted", about: noted, library: library) { String(localized: "The index was not told of the notes (code \($0)).") }
    }
}
