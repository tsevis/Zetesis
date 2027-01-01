import Foundation
import Testing

struct SafetyChoicesTests {
    /// The words taught about one topic, by library.
    private func lessons(_ words: [String: String]) throws -> Data {
        try JSONSerialization.data(withJSONObject: words.mapValues { ["Art": ["words": [$0], "refused": [Any]()] as [String: Any]] })
    }
    private func words(_ value: Any?) throws -> [String: String?] {
        try JSONDecoder().decode([String: [String: TopicLessons]].self, from: #require(value as? Data)).mapValues { $0["Art"]?.words?.first }
    }

    /// A collection with a password of so many rounds.
    private func vault(_ rounds: Int) throws -> Data {
        try JSONEncoder().encode(PrivateVault(password: PrivatePassword(salt: Data([1]), rounds: rounds, hash: Data([2]))))
    }

    /// Catches a damaged private collection that takes the place of the good one in the copies, or keeps it from coming back.
    @Test func aDamagedPrivateCollectionIsALostOne() throws {
        let damaged = Data(#"{"collection":"#.utf8)
        let copy = try PropertyListSerialization.propertyList(from: SafetyChoices.pack(["privateCollection": damaged]), format: nil)
        #expect((copy as? [String: Any])?.isEmpty == true)
        let back = try SafetyChoices.returning(to: SafetyChoices.pack(["privateCollection": try vault(1)]), over: ["privateCollection": damaged], library: "/A")
        #expect(try JSONDecoder().decode(PrivateVault.self, from: #require(back["privateCollection"] as? Data)).password?.rounds == 1)
    }

    @Test func aCopyBringsBackOneLibraryAndNeverOpensThePrivateCollection() throws {
        let copy = try SafetyChoices.pack(["declaredTopics": ["/A": ["Old"], "/B": ["Old"]], "privateCollection": try vault(1),
                                           "copiesSetAside": ["/A": ["x"]], "windowLessons": try lessons(["/A": "old", "/B": "old"]), "AppleLanguages": ["el"]])
        let now: [String: Any] = ["declaredTopics": ["/A": ["New"], "/B": ["New"]], "hiddenFindings": ["/A": ["f"], "/B": ["g"]],
                                  "privateCollection": try vault(2), "windowLessons": try lessons(["/B": "new"])]
        let back = try SafetyChoices.returning(to: copy, over: now, library: "/A")
        #expect(back["declaredTopics"] as? [String: [String]] == ["/A": ["Old"], "/B": ["New"]])
        #expect(back["hiddenFindings"] as? [String: [String]] == ["/B": ["g"]])
        #expect(try words(back["windowLessons"]) == ["/A": "old", "/B": "new"])
        #expect(back["privateCollection"] == nil)
        #expect(back["copiesSetAside"] as? [String: [String]] == ["/A": ["x"]])
        #expect(back["AppleLanguages"] == nil)
    }

    /// A copy made while the trays could not be read says so: going back to it must not empty the trays made since.
    @Test func whatACopyCouldNotReadStaysAsItIsNow() throws {
        let tray = try JSONEncoder().encode(StudyRecord().putting("Kosmos", in: .reading)), broken = Data("{".utf8)
        let copy = try SafetyChoices.pack(["study": ["/A": broken, "/B": tray], "windowLessons": broken, "declaredTopics": ["/A": ["Old"]]])
        let back = try SafetyChoices.returning(to: copy, over: ["study": ["/A": tray, "/B": broken], "windowLessons": try lessons(["/A": "new"])], library: "/A")
        #expect(back["study"] == nil)
        #expect(back["windowLessons"] == nil)
        #expect(back["declaredTopics"] as? [String: [String]] == ["/A": ["Old"]])
        let other = try SafetyChoices.returning(to: copy, over: ["study": ["/A": tray, "/B": broken]], library: "/B")
        #expect(other["study"] as? [String: Data] == ["/A": tray, "/B": tray])
    }

    /// Copies put aside come back from a safety copy for the library that lost its list, and for no other.
    @Test func aLostListOfCopiesComesBackForItsLibrary() throws {
        let copy = try SafetyChoices.pack(["copiesSetAside": ["/A": ["x"], "/B": ["y"]]]), now: [String: Any] = ["/A": 7, "/B": ["z"]]
        #expect(try SafetyChoices.returning(to: copy, over: ["copiesSetAside": now], library: "/A")["copiesSetAside"] as? [String: [String]] == ["/A": ["x"], "/B": ["z"]])
        #expect(try SafetyChoices.returning(to: copy, over: ["copiesSetAside": now], library: "/B")["copiesSetAside"] == nil)
    }
}
