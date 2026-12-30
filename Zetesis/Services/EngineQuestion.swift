import Foundation

/// Asks the engine something: JSON in, JSON out.
enum EngineQuestion {
    static func ask<Question: Encodable & Sendable, Answer: Decodable & Sendable>(
        _ job: String, _ question: Question, library: URL, as answer: Answer.Type
    ) async throws -> Answer {
        let said = try await EngineProgram.run(job, about: question, library: library, stopsWhenCancelled: true) {
            String(localized: "Your books could not be asked (code \($0)).")
        }
        return try JSONDecoder().decode(Answer.self, from: said)
    }
}
