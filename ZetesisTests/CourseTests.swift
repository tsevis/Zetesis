import Foundation
import Testing

@Suite struct CourseTests {
    private static let years = [1: 2001, 2: 1997, 3: 2004, 4: 2010, 5: 2024, 6: 2025, 7: 1990, 9: 2012]

    /// 1 to 3 are cited most; 7 is older than them all, 8 has no year, and 5 cites more of the library than 6.
    private static func course(of ids: ClosedRange<Int64> = 1...9, plan: Course.Plan = Course.Plan()) -> Course {
        let cites: [Int64: [Int64]] = [4: [1, 2, 3, 7], 5: [1, 2, 3, 4, 8], 6: [1], 9: [2, 3]]
        let books = Dictionary(uniqueKeysWithValues: ids.map { id in
            (id, Book(id: id, key: "k\(id)", title: "", author: "", topic: "A", tags: [], autoTopic: false, files: [], markdown: [],
                      folder: nil, images: 0, pages: 8, added: .distantPast))
        })
        let entries = ids.map { PaperCatalog.Entry(book: $0, sure: true, title: "", author: "", year: "", doi: "", arxiv: "", cites: cites[$0] ?? []) }
        let papers = Papers(catalog: PaperCatalog(papers: entries, missing: []), record: StudyRecord(), books: books)
        return Course(of: Array(ids), in: papers, plan: plan, thisYear: 2026, year: { years[Int($0)] }, keys: { ["k\($0)"] })
    }

    /// Catches a course that begins with the newest, or that hides a paper because it has no place in the order.
    @Test func theMostCitedComeFirstByYearAndNothingIsLost() {
        let course = Self.course()
        #expect(course.papers[.basics] == [2, 1, 3])
        #expect(course.papers[.later] == [4])
        #expect(course.papers[.today] == [5, 6])
        #expect(Set(course.papers[.further] ?? []) == [7, 8, 9])
    }

    /// Catches the course made of three papers that have little to do with each other.
    @Test func aSmallTopicIsOnlyListed() {
        #expect(Self.course(of: 1...5).lessons.isEmpty)
        #expect(Self.course(of: 1...5).papers[.further]?.count == 5)
    }

    /// Catches the button that offers again what was read, or that forgets the paper one is in the middle of.
    @Test func theNextIsWhatWasBegunAndThenTheFirstUnread() {
        let course = Self.course()
        #expect(course.next { _ in nil } == 2)
        #expect(course.next { $0 == 2 ? .done : nil } == 1)
        #expect(course.next { $0 == 2 ? .done : $0 == 4 ? .reading : nil } == 4)
        #expect(course.next { _ in .done } == nil)
    }

    /// Catches the paper that was taken out and comes back, and the one that was moved and goes back to its year.
    @Test func whatThePersonSaysOutweighsTheGuess() {
        let plan = Course.Plan().placing("k1", in: .further, copies: []).placing("k8", in: .basics, copies: []).arranging(["k8", "k2", "k3"])
        #expect(Self.course(plan: plan).papers[.basics] == [8, 2, 3])
        #expect(Self.course(plan: plan).part(of: 1) == .further)
        #expect(Self.course(plan: plan.placing("k1", in: nil, copies: [])).part(of: 1) == .basics)
    }

    /// Catches a paper that comes to a part later and is lost, or upsets the order the person gave the others.
    @Test func aNewcomerDoesNotUpsetTheOrderOfTheOthers() {
        #expect(Self.course(plan: Course.Plan().arranging(["k3", "k2"])).papers[.basics] == [3, 1, 2])
    }

    /// Catches the plan that is gone after the app is opened again.
    @Test func thePlanIsKept() throws {
        let record = StudyRecord().planning(Course.Plan().placing("a", in: .today, copies: []).arranging(["b", "a"]))
        #expect(try JSONDecoder().decode(StudyRecord.self, from: JSONEncoder().encode(record)) == record)
    }
}
