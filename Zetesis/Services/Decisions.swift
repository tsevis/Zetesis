import Foundation
import os

/// What a person decides about a library, kept in the settings by the library's place.
enum Decision: String, CaseIterable {
    case declaredTopics, hiddenFindings, study, chosenLanguages, paperShelves
    case dismissedGroups = "dismissedTopicGroups", sentBack = "booksSentBackFromCarts", lessons = "windowLessons", seenBooks = "windowSeenBooks", brought = "windowDownloads"
    case setAside = "copiesSetAside", movedAside = "copiesMovedAside", folders = "libraryFolders"

    /// All the libraries' are one JSON; of the others each library's stands by itself.
    fileprivate var isJSON: Bool { [.lessons, .seenBooks, .brought].contains(self) }

    /// What is kept for one library is in the form this version writes.
    fileprivate func canRead(_ kept: Any) -> Bool {
        func holds<Value: Decodable>(_ type: Value.Type) -> Bool { Self.value(kept, as: type) != nil }
        return switch self {
        case .declaredTopics, .hiddenFindings, .setAside, .paperShelves: kept is [String]
        case .dismissedGroups: kept is [[String]]
        case .sentBack: kept is [String: [String]]
        case .chosenLanguages, .folders: kept is [String: String]
        case .study: holds(StudyRecord.self)
        case .lessons: holds([String: TopicLessons].self)
        case .seenBooks: holds([String: [WindowBook]].self)
        case .brought: holds([BroughtBook].self)
        case .movedAside: holds([AsideFolder.Copy].self)
        }
    }

    /// A value kept as JSON, by itself or in the JSON of all the libraries.
    fileprivate static func value<Value: Decodable>(_ kept: Any, as type: Value.Type) -> Value? {
        guard let data = kept as? Data ?? (JSONSerialization.isValidJSONObject(kept) ? try? JSONSerialization.data(withJSONObject: kept) : nil) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    // MARK: All the libraries'

    /// Nil when what is kept cannot be read at all.
    func libraries(in kept: Any) -> [String: Any]? {
        isJSON ? (kept as? Data).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } : kept as? [String: Any]
    }

    func packed(_ libraries: [String: Any]) throws -> Any {
        isJSON ? try JSONSerialization.data(withJSONObject: libraries, options: .sortedKeys) : libraries
    }

    /// What is kept without what cannot be read, and the libraries that had such; nil for all of them.
    func sound(_ kept: Any) -> (libraries: [String: Any], damaged: [String]?) {
        guard let all = libraries(in: kept) else { return ([:], nil) }
        let sound = all.filter { canRead($0.value) }
        return (sound, all.keys.filter { sound[$0] == nil }.sorted())
    }
}

/// Reads the decisions and keeps the new ones. What cannot be read is never written over: it is put aside first, for a
/// version of Zetesis that can read it, and the person is told.
struct DecisionStore {
    private struct NotKnown: LocalizedError { var errorDescription: String? { "the one that is there cannot be read" } }

    static var standard: DecisionStore { DecisionStore(settings: .standard) }
    private static let asideEnding = "Unreadable"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "decisions")

    /// What the person is told of decisions that cannot be read.
    static var trouble: String {
        String(localized: "Some of your choices for this library could not be read. Nothing was deleted. Go back to a safety copy, in Settings under Updates.")
    }

    let settings: UserDefaults

    static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }

    /// Nil when there is none, or it cannot be read.
    func load<Value>(_ decision: Decision, for library: URL) -> Value? { kept(decision, library) as? Value }

    func loadJSON<Value: Decodable>(_ decision: Decision, for library: URL) -> Value? { kept(decision, library).flatMap { Decision.value($0, as: Value.self) } }

    private func kept(_ decision: Decision, _ library: URL) -> Any? {
        settings.object(forKey: decision.rawValue).flatMap(decision.libraries)?[Self.id(of: library)]
    }

    func keep(_ value: Any, as decision: Decision, for library: URL) {
        do { try save(value, as: decision, for: library) } catch { say(error, decision) }
    }

    func keepJSON(_ value: some Encodable, as decision: Decision, for library: URL) {
        do {
            let data = try JSONEncoder().encode(value)
            try save(decision.isJSON ? JSONSerialization.jsonObject(with: data) : data, as: decision, for: library)
        } catch { say(error, decision) }
    }

    private func say(_ error: any Error, _ decision: Decision) {
        Self.log.error("\(decision.rawValue, privacy: .public) was not kept: \(error.localizedDescription, privacy: .public)")
    }

    private func save(_ value: Any, as decision: Decision, for library: URL) throws {
        let id = Self.id(of: library)
        // With a new list of folders the next update would go on, and take the books of the old ones for removed.
        if decision == .folders, unreadable(for: library).contains(.folders) { throw NotKnown() }
        keepUnreadable(decision, id)
        let others = settings.object(forKey: decision.rawValue).flatMap(decision.libraries) ?? [:]
        settings.set(try decision.packed(others.merging([id: value]) { $1 }), forKey: decision.rawValue)
    }

    // MARK: What cannot be read

    /// The decisions about this library that are there and cannot be read.
    func unreadable(for library: URL) -> [Decision] {
        Decision.allCases.filter { decision in
            guard let kept = settings.object(forKey: decision.rawValue) else { return false }
            return decision.sound(kept).damaged?.contains(Self.id(of: library)) ?? true
        }
    }

    /// Puts aside what is about to be written over and cannot be read.
    func keepUnreadable(_ decision: Decision, _ library: String) {
        guard let kept = settings.object(forKey: decision.rawValue) else { return }
        let lost: Any? = switch decision.sound(kept).damaged {
        case nil: kept
        case let damaged? where damaged.contains(library): decision.libraries(in: kept)?[library].flatMap { try? decision.packed([library: $0]) }
        default: nil
        }
        guard let lost else { return }
        let key = decision.rawValue + Self.asideEnding
        settings.set((settings.array(forKey: key) ?? []) + [lost], forKey: key)
    }
}
