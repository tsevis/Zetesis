import Foundation
import Testing

struct SafetyChoicesTests {
    private func json(_ value: Any?) throws -> [String: [String]] { try JSONDecoder().decode([String: [String]].self, from: #require(value as? Data)) }

    @Test func aCopyBringsBackOneLibraryAndNeverOpensThePrivateCollection() throws {
        let copy = try SafetyChoices.pack(["declaredTopics": ["/A": ["Old"], "/B": ["Old"]], "privateCollection": Data("no password".utf8),
                                           "copiesSetAside": ["/A": ["x"]], "windowLessons": Data(#"{"/A":["old"],"/B":["old"]}"#.utf8), "AppleLanguages": ["el"]])
        let now: [String: Any] = ["declaredTopics": ["/A": ["New"], "/B": ["New"]], "hiddenFindings": ["/A": ["f"], "/B": ["g"]],
                                  "privateCollection": Data("password".utf8), "windowLessons": Data(#"{"/B":["new"]}"#.utf8)]
        let back = try SafetyChoices.returning(to: copy, over: now, library: "/A")
        #expect(back["declaredTopics"] as? [String: [String]] == ["/A": ["Old"], "/B": ["New"]])
        #expect(back["hiddenFindings"] as? [String: [String]] == ["/B": ["g"]])
        #expect(try json(back["windowLessons"]) == ["/A": ["old"], "/B": ["new"]])
        #expect(back["privateCollection"] == nil)
        #expect(back["copiesSetAside"] as? [String: [String]] == ["/A": ["x"]])
        #expect(back["AppleLanguages"] == nil)
    }
}
