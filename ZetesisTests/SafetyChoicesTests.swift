import Foundation
import Testing

struct SafetyChoicesTests {
    private func json(_ value: Any?) throws -> [String: [String]] { try JSONDecoder().decode([String: [String]].self, from: #require(value as? Data)) }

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
                                           "copiesSetAside": ["/A": ["x"]], "windowLessons": Data(#"{"/A":["old"],"/B":["old"]}"#.utf8), "AppleLanguages": ["el"]])
        let now: [String: Any] = ["declaredTopics": ["/A": ["New"], "/B": ["New"]], "hiddenFindings": ["/A": ["f"], "/B": ["g"]],
                                  "privateCollection": try vault(2), "windowLessons": Data(#"{"/B":["new"]}"#.utf8)]
        let back = try SafetyChoices.returning(to: copy, over: now, library: "/A")
        #expect(back["declaredTopics"] as? [String: [String]] == ["/A": ["Old"], "/B": ["New"]])
        #expect(back["hiddenFindings"] as? [String: [String]] == ["/B": ["g"]])
        #expect(try json(back["windowLessons"]) == ["/A": ["old"], "/B": ["new"]])
        #expect(back["privateCollection"] == nil)
        #expect(back["copiesSetAside"] as? [String: [String]] == ["/A": ["x"]])
        #expect(back["AppleLanguages"] == nil)
    }
}
