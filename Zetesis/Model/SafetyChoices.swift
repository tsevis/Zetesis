import Foundation

/// The person's choices that the app keeps in its settings, as they go into a safety copy and come back from it.
enum SafetyChoices {
    /// Decisions about the books, kept per library: a copy brings back this library's and leaves the others'.
    private static let decisions = ["declaredTopics", "dismissedTopicGroups", "booksSentBackFromCarts", "chosenLanguages", "hiddenFindings",
                                    "study", "windowLessons"]
    /// These come back only when they are lost. The private collection would else open without its password; copies set
    /// aside have had their files moved since, and a folder may have been added.
    private static let onlyWhenLost = ["privateCollection", "copiesSetAside", "copiesMovedAside", "libraryFolders"]

    /// What a copy holds; the same choices are the same bytes.
    static func pack(_ settings: [String: Any]) throws -> Data {
        let kept = settings.filter { (decisions + onlyWhenLost).contains($0.key) && !isDamaged($0.key, $0.value) }
        return try PropertyListSerialization.data(fromPropertyList: kept, format: .xml, options: 0)
    }

    /// The settings to write to go back to a copy; an empty value stands for a decision that was not made yet then.
    static func returning(to copy: Data, over settings: [String: Any], library: String) throws -> [String: Any] {
        guard let kept = try PropertyListSerialization.propertyList(from: copy, format: nil) as? [String: Any] else { throw CocoaError(.propertyListReadCorrupt) }
        let lost = kept.filter { onlyWhenLost.contains($0.key) && settings[$0.key].map { [key = $0.key] in isDamaged(key, $0) } ?? true }
        return try decisions.reduce(into: lost) { all, key in
            guard kept[key] != nil || settings[key] != nil else { return }
            if kept[key] is Data || settings[key] is Data {
                // Kept as JSON of all the libraries.
                let entries = merged(json(kept[key]), into: json(settings[key]), library)
                all[key] = try JSONSerialization.data(withJSONObject: entries, options: .sortedKeys)
            } else {
                all[key] = merged(kept[key] as? [String: Any] ?? [:], into: settings[key] as? [String: Any] ?? [:], library)
            }
        }
    }

    /// A private collection that cannot be read is as good as lost, and must not push a sound one out of the copies.
    private static func isDamaged(_ key: String, _ value: Any) -> Bool {
        key == "privateCollection" && (value as? Data).flatMap { try? JSONDecoder().decode(PrivateVault.self, from: $0) } == nil
    }

    private static func merged(_ kept: [String: Any], into now: [String: Any], _ library: String) -> [String: Any] {
        var all = now
        all[library] = kept[library]
        return all
    }

    /// What cannot be read holds nothing.
    private static func json(_ value: Any?) -> [String: Any] {
        (value as? Data).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }
}
