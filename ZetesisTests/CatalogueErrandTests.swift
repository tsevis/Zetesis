import Foundation
import Synchronization
import Testing

/// The errand between the engine's questions and the catalogue, with neither of them there.
@Suite struct CatalogueErrandTests {
    private struct Offline: Error {}

    private static let questions = ["one", "two", "three"].map { CatalogueQuestion(by: "title", keys: [$0], query: $0) }

    /// An engine that is done with a question once its answer can be read.
    private final class Engine: Sendable {
        let left = Mutex(CatalogueErrandTests.questions)
        /// So many books may be left when the numbers are used.
        let spare: Int

        init(spare: Int = 0) { self.spare = spare }

        func tell(_ answers: [CatalogueAnswer]) -> CatalogueErrand.Told {
            let done = answers.filter { $0.answer != "garbage" }
            let questions = left.withLock { left in
                left.removeAll { question in done.contains { $0.query == question.query } }
                return left
            }
            return .init(questions: questions, left: questions.count, learnt: done.count, ready: questions.count <= spare)
        }
    }

    /// What comes of an errand where each question gets one of these: numbers, garbage, or an error; and what was asked.
    private func run(_ engine: Engine, saying says: [String: String]) async throws -> (outcome: CatalogueErrand.Outcome, asked: [String]) {
        let asked = Mutex<[String]>([])
        let outcome = try await CatalogueErrand(tell: { engine.tell($0) }, ask: { question in
            asked.withLock { $0.append(question.query) }
            if says[question.query] == "error" { throw Offline() }
            return says[question.query] ?? "numbers"
        }).run()
        return (outcome, asked.withLock(\.self))
    }

    @Test func theTopicsAreJudgedWhenTheBooksAreDone() async throws {
        #expect(try await run(Engine(), saying: [:]).outcome.hasNews)
        let nothingToAsk = Engine()
        nothingToAsk.left.withLock { $0 = [] }
        #expect(try await !run(nothingToAsk, saying: [:]).outcome.hasNews)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["garbage", "error"]) func aBadQuestionIsPutOnceAndDoesNotStopTheOthers(how: String) async throws {
        let engine = Engine(spare: 1)
        let (outcome, asked) = try await run(engine, saying: ["one": how])
        #expect(asked == ["one", "two", "three"] && engine.left.withLock { $0.map(\.query) } == ["one"])
        #expect(outcome.hasNews && (outcome.trouble != nil) == (how == "error"))
    }

    @Test func aServiceThatIsDownIsLeftAlone() async throws {
        let engine = Engine()
        engine.left.withLock { $0.append(.init(by: "title", keys: ["four"], query: "four")) }
        let (outcome, asked) = try await run(engine, saying: ["two": "error", "three": "error", "four": "error"])
        // What came before is kept.
        #expect(asked == ["one", "two", "three"] && engine.left.withLock(\.count) == 3)
        #expect(!outcome.hasNews && outcome.trouble != nil)
    }

    @Test func onlyTurningTheInternetOnGivesConsentForOnesOwnBooks() {
        // "Look for Them" sets a switch that is on already: it asks for free copies, not about one's own books.
        for consent in [nil, false, true] { #expect(OwnBooksConsent.after(switching: true, from: true, consent: consent) == consent) }
        #expect(OwnBooksConsent.after(switching: true, from: false, consent: false) == true)
        #expect(OwnBooksConsent.after(switching: false, from: true, consent: true) == nil)
    }
}
