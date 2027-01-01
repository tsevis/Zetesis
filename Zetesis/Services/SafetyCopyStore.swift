import Foundation

/// A dated copy of the topics and the choices, as the engine lists it (EngineSwift/SafetyCopies.swift).
struct SafetyCopy: Decodable, Identifiable, Sendable {
    let name: String
    let made: Double
    /// How many books had a topic.
    let topics: Int

    var id: String { name }
    var date: Date { Date(timeIntervalSince1970: made) }
}

enum SafetyCopyStore {
    private struct Return: Encodable { let name: String, choices: Data }

    private static func now() throws -> Data { try SafetyChoices.pack(UserDefaults.standard.dictionaryRepresentation()) }

    /// Makes a copy, unless nothing has changed since the last one.
    static func keep(for library: URL) async throws {
        try await EngineProgram.run("keep", with: try now(), library: library, failure: failure)
    }

    /// Newest first.
    static func all(for library: URL) async throws -> [SafetyCopy] {
        try JSONDecoder().decode([SafetyCopy].self, from: await EngineProgram.run("copies", library: library, failure: failure)).reversed()
    }

    /// Topics and choices as they were. What is there now is kept first.
    static func goBack(to copy: SafetyCopy, for library: URL) async throws {
        let kept = try await EngineProgram.run("go-back", about: Return(name: copy.name, choices: try now()), library: library, failure: failure)
        let settings = UserDefaults.standard, id = library.standardizedFileURL.path(percentEncoded: false)
        for (key, value) in try SafetyChoices.returning(to: kept, over: settings.dictionaryRepresentation(), library: id) {
            if let decision = Decision(rawValue: key) { DecisionStore.standard.keepUnreadable(decision, id) }
            // It comes back only where the one there is cannot be read.
            if key == PrivateStore.key, let old = settings.data(forKey: key) { settings.set(old, forKey: PrivateStore.unreadableKey) }
            settings.set(value, forKey: key)
        }
    }

    private static func failure(_ status: Int32) -> String { String(localized: "The safety copies did not work (code \(status)).") }
}
