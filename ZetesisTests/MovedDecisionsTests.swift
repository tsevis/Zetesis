import Foundation
import Testing

/// What a person said of a paper or of a book's language goes with it when its file is renamed or moved.
struct MovedDecisionsTests {
    private let moves = ["old/a": "new/a"]

    @Test func everythingSaidOfAPaperGoesWithItsFile() {
        let fix = StudyRecord.Correction(title: "A", author: "B", year: "2001")
        func record(_ key: String) -> StudyRecord {
            StudyRecord().putting("x", in: .reading).putting(key, in: .reading).putting("y", in: .reading).calling([key], paper: true).correcting(key, fix)
                .planning(Course.Plan(parts: [key: .basics], order: ["x", key, "y"]))
        }
        #expect(record("old/a").following(moves) == record("new/a"))
        #expect(StudyRecord().putting("x", in: .done).following(moves) == StudyRecord().putting("x", in: .done))
    }

    /// A paper is in one tray, and two lost copies may be one file now: how far the person came with either counts.
    @Test func twoCopiesThatBecameOneAreInOneTray() {
        let record = StudyRecord().putting("old/a", in: .toRead).putting("old/b", in: .done).following(["old/a": "new", "old/b": "new"])
        #expect(StudyRecord.Tray.allCases.filter { record.trays[$0]?.contains("new") == true } == [.done])
    }

    /// What was said since, of the file where it is now, is the later word.
    @Test func whatWasSaidOfTheNewPlaceStays() {
        let record = StudyRecord().putting("old/a", in: .toRead).putting("new/a", in: .done).calling(["old/a"], paper: false).calling(["new/a"], paper: true)
        #expect(record.following(moves) == StudyRecord().putting("new/a", in: .done).putting("z", in: .toRead).putting("z", in: nil).calling(["new/a"], paper: true))
        let chosen = ChosenLanguages(codes: ["old/a": "el", "new/a": "it", "b": "fr"])
        #expect(chosen.following(moves).codes == ["new/a": "it", "b": "fr"])
    }
}
