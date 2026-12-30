import Foundation

/// Moves books between topics through the engine (EngineSwift/SetTopic.swift), which waits for its turn at topics.json,
/// so the app and an update never write it at the same time.
enum TopicEditor {
    static func apply(_ moves: [TopicMove], library: URL) async throws {
        try await EngineProgram.run("set-topic", about: moves, library: library) { String(localized: "The topic was not changed (code \($0)).") }
    }
}
