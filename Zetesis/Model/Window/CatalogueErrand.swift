import Foundation

/// A question about some of the library's own books, as the engine puts it (EngineSwift/Catalogue.swift).
struct CatalogueQuestion: Codable, Hashable, Sendable {
    let by: String, keys: [String], query: String
}

/// The question again, with what the catalogue said.
struct CatalogueAnswer: Encodable, Sendable {
    let by: String, keys: [String], query: String, answer: String

    init(_ question: CatalogueQuestion, answer: String) {
        (by, keys, query, self.answer) = (question.by, question.keys, question.query, answer)
    }
}

/// Carries the engine's questions to the catalogue and the answers back, until nothing new is left to ask.
struct CatalogueErrand: Sendable {
    /// `ready`: so many books are done that the topics can be judged by their numbers.
    struct Told: Decodable, Sendable { let questions: [CatalogueQuestion], left: Int, learnt: Int, ready: Bool }
    /// What came of it. A book whose question failed is asked about again in the next errand, never taken for unknown.
    struct Outcome: Sendable { let hasNews: Bool, left: Int, trouble: (any Error)? }

    /// One question may be at fault itself. When so many fail in a row, it is the network or the service.
    static let mostFailures = 2

    /// Gives the engine the answers, and hears what to ask next.
    let tell: @Sendable ([CatalogueAnswer]) async throws -> Told
    let ask: @Sendable (CatalogueQuestion) async throws -> String

    func run() async throws -> Outcome {
        var put: Set<CatalogueQuestion> = [], learnt = 0, failures = 0, trouble: (any Error)?
        var told = try await tell([])
        while failures < Self.mostFailures {
            // The engine puts a question again when it has no answer that it can read.
            let fresh = told.questions.filter { !put.contains($0) }
            var answers: [CatalogueAnswer] = []
            for question in fresh where failures < Self.mostFailures {
                try Task.checkCancellation()
                put.insert(question)
                do {
                    answers.append(.init(question, answer: try await ask(question)))
                    failures = 0
                } catch { (trouble, failures) = (error, failures + 1) }
            }
            guard !answers.isEmpty else { break }
            told = try await tell(answers)
            learnt += told.learnt
        }
        return Outcome(hasNews: learnt > 0 && told.ready, left: told.left, trouble: trouble)
    }
}
