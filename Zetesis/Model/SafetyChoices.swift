import Foundation

/// The person's choices that the app keeps in its settings, as they go into a safety copy and come back from it.
enum SafetyChoices {
    /// Decisions about the books, kept per library: a copy brings back this library's and leaves the others'.
    private static let decisions = ["declaredTopics", "dismissedTopicGroups", "booksSentBackFromCarts", "chosenLanguages", "hiddenFindings",
                                    "study", "windowLessons"]
    /// These come back only when they are lost. The private collection would else open without its password; copies set
    /// aside have had their files moved since, and a folder may have been added.
    private static let onlyWhenLost = ["privateCollection", "copiesSetAside", "copiesMovedAside", "libraryFolders"]
    /// Which decisions of which libraries could not be read when a copy was made, and are not in it; of no library named, of all.
    private static let missing = "unreadable"

    /// What a copy holds; the same choices are the same bytes.
    static func pack(_ settings: [String: Any]) throws -> Data {
        var kept = settings.filter { (decisions + onlyWhenLost).contains($0.key) && !isDamaged($0.key, $0.value) }
        var unread: [String: [String]] = [:]
        for (key, value) in kept {
            guard let decision = Decision(rawValue: key) else { continue }
            let (sound, damaged) = decision.sound(value)
            guard damaged != [] else { continue }
            kept[key] = damaged == nil ? nil : try decision.packed(sound)
            unread[key] = damaged ?? []
        }
        if !unread.isEmpty { kept[missing] = unread }
        return try PropertyListSerialization.data(fromPropertyList: kept, format: .xml, options: 0)
    }

    /// The settings to write to go back to a copy; an empty value stands for a decision that was not made yet then.
    static func returning(to copy: Data, over settings: [String: Any], library: String) throws -> [String: Any] {
        guard let kept = try PropertyListSerialization.propertyList(from: copy, format: nil) as? [String: Any] else { throw CocoaError(.propertyListReadCorrupt) }
        let unread = kept[missing] as? [String: [String]] ?? [:]
        let lost = try onlyWhenLost.reduce(into: [String: Any]()) { all, key in
            guard let copy = kept[key] else { return }
            guard let now = settings[key], !isDamaged(key, now) else { return all[key] = copy }
            // Only this library's may be lost.
            guard let decision = Decision(rawValue: key), decision.sound(now).damaged?.contains(library) ?? true,
                  let mine = decision.libraries(in: copy)?[library] else { return }
            all[key] = try decision.packed((decision.libraries(in: now) ?? [:]).merging([library: mine]) { $1 })
        }
        return try decisions.reduce(into: lost) { all, key in
            guard let decision = Decision(rawValue: key), kept[key] != nil || settings[key] != nil else { return }
            // The copy does not say what was decided: what there is now stays.
            if let unread = unread[key], unread.isEmpty || unread.contains(library) { return }
            var libraries = settings[key].flatMap(decision.libraries) ?? [:]
            libraries[library] = kept[key].flatMap(decision.libraries)?[library]
            all[key] = try decision.packed(libraries)
        }
    }

    /// A private collection that cannot be read is as good as lost, and must not push a sound one out of the copies.
    private static func isDamaged(_ key: String, _ value: Any) -> Bool {
        key == "privateCollection" && (value as? Data).flatMap { try? JSONDecoder().decode(PrivateVault.self, from: $0) } == nil
    }
}
