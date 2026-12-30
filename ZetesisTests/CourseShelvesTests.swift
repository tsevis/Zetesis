import Foundation
import Testing

/// The arrows on the board of a course.
@Suite struct CourseShelvesTests {
    private func shelves(_ parts: [Course.Part]) -> CourseShelves {
        // 1, 2, 3 are cited by two each and old; the others are only listed.
        let papers = Papers(catalog: PaperCatalog(papers: [], missing: []), record: StudyRecord(), books: [:])
        let plan = Course.Plan(parts: ["1": .basics, "2": .basics, "3": .basics, "4": .later, "5": .today, "6": .today])
        let course = Course(of: Array(1...8), in: papers, plan: plan, thisYear: 2026, year: { Int($0) + 2000 }, keys: { [String($0)] })
        return CourseShelves(course, parts: parts, across: 2)
    }

    @Test func theArrowsGoToWhatStandsThere() {
        let board = shelves(Course.Part.lessons)
        #expect(board.shelves.map(\.papers) == [[1, 2], [3], [4], [5, 6]])
        #expect(board.neighbour(of: nil, .down) == 1)
        #expect(board.neighbour(of: 2, .right) == 3)
        // Under the second paper there is none: the last of the shorter ledge is the nearest.
        #expect(board.neighbour(of: 2, .down) == 3)
        #expect(board.neighbour(of: 6, .up) == 4)
        #expect(board.neighbour(of: 6, .down) == nil)
        #expect(board.neighbour(of: 1, .left) == nil)
    }
}
