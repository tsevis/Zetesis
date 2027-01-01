import Foundation
import Testing

/// A decision that cannot be read is not one that was never made.
struct DecisionsTests {
    private let name = "zetesis-decisions-\(UUID().uuidString)"
    private let library = URL(filePath: "/Books", directoryHint: .isDirectory), other = URL(filePath: "/Others", directoryHint: .isDirectory)
    private var id: String { DecisionStore.id(of: library) }

    /// Settings of its own, never the person's.
    private func withStore(_ work: (DecisionStore) throws -> Void) throws {
        let settings = try #require(UserDefaults(suiteName: name))
        defer { settings.removePersistentDomain(forName: name) }
        try work(DecisionStore(settings: settings))
    }

    @Test("Trays that cannot be read are put aside before new ones take their place")
    func trays() throws {
        try withStore { store in
            let broken = Data("{\"trays\":".utf8)
            store.settings.set([id: broken], forKey: "study")
            store.keepJSON(StudyRecord().putting("Kosmos", in: .reading), as: .study, for: other)
            #expect(store.unreadable(for: library) == [.study])
            #expect(store.unreadable(for: other).isEmpty)
            store.keepJSON(StudyRecord().putting("Kosmos", in: .reading), as: .study, for: library)
            let read: StudyRecord? = store.loadJSON(.study, for: library)
            #expect(read?.trays[.reading] == ["Kosmos"])
            #expect(store.settings.array(forKey: "studyUnreadable") as? [[String: Data]] == [[id: broken]])
            #expect(store.unreadable(for: library).isEmpty)
        }
    }

    @Test("So are lessons, which all the libraries keep in one")
    func lessons() throws {
        try withStore { store in
            let broken = Data("{\"/Others".utf8), taught = ["Art": TopicLessons(words: ["mosaic"])]
            store.settings.set(broken, forKey: "windowLessons")
            #expect(store.unreadable(for: library) == [.lessons])
            store.keepJSON(taught, as: .lessons, for: library)
            #expect(store.loadJSON(.lessons, for: library) == taught)
            #expect(store.settings.array(forKey: "windowLessonsUnreadable") as? [Data] == [broken])
        }
    }

    @Test("One library's damaged lessons do not take away another's")
    func lessonsOfAnother() throws {
        try withStore { store in
            let taught = ["Art": TopicLessons(words: ["mosaic"])]
            store.keepJSON(taught, as: .lessons, for: other)
            let kept = try #require(store.settings.data(forKey: "windowLessons"))
            var all = try #require(JSONSerialization.jsonObject(with: kept) as? [String: Any])
            all[id] = ["Art": 7]
            store.settings.set(try JSONSerialization.data(withJSONObject: all), forKey: "windowLessons")
            #expect(store.loadJSON(.lessons, for: other) == taught)
            #expect(store.unreadable(for: library) == [.lessons])
            store.keepJSON(taught, as: .lessons, for: library)
            #expect(store.loadJSON(.lessons, for: other) == taught)
            #expect(store.settings.array(forKey: "windowLessonsUnreadable")?.count == 1)
        }
    }

    @Test("New folders do not take the place of a list that cannot be read: the books of the old ones would go")
    func folders() throws {
        try withStore { store in
            store.settings.set([id: 7], forKey: "libraryFolders")
            store.keep(["Papers": "/disk/Papers"], as: .folders, for: library)
            #expect(store.unreadable(for: library) == [.folders])
            store.keep(["Papers": "/disk/Papers"], as: .folders, for: other)
            #expect(store.load(.folders, for: other) == ["Papers": "/disk/Papers"])
        }
    }

    @Test("A list of another form is put aside too, and a sound one is not", arguments: [Decision.hiddenFindings, .setAside, .declaredTopics, .paperShelves])
    func lists(_ decision: Decision) throws {
        try withStore { store in
            store.keep(["a"], as: decision, for: library)
            store.keep(["a", "b"], as: decision, for: library)
            #expect(store.settings.array(forKey: decision.rawValue + "Unreadable") == nil)
            store.settings.set([id: 7], forKey: decision.rawValue)
            store.keep(["c"], as: decision, for: library)
            #expect(store.load(decision, for: library) == ["c"])
            #expect(store.settings.array(forKey: decision.rawValue + "Unreadable") as? [[String: Int]] == [[id: 7]])
        }
    }

    @Test("The list of downloads is found again, and is not taken for one that cannot be read")
    func downloads() throws {
        try withStore { store in
            let brought = [BroughtBook(book: WindowBook(id: "a", title: "Mosaics", author: "", year: "1900", scan: "mosaics00"), path: "/Books/Mosaics.pdf")]
            store.keepJSON(brought, as: .brought, for: library)
            #expect(store.loadJSON(.brought, for: library) == brought)
            #expect(store.unreadable(for: library).isEmpty)
        }
    }
}
