import Foundation
import Observation
import os

/// Learns the numbers librarians gave the library's own books, from Open Library, while the person lets it. The engine
/// files the books by them (EngineSwift/Witnesses.swift).
@MainActor
final class CatalogueDesk {
    private var errand: Task<Void, Never>?
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "catalogue")

    private struct Call: Encodable { let answers: [CatalogueAnswer], books: [String] }

    /// - Parameters:
    ///   - books: the keys of those that may be asked about now; the engine knows of no private ones.
    ///   - news: called when nearly all the books are done and some have a number they did not have.
    func ask(about library: URL, through web: OpenWeb, books: @escaping @MainActor @Sendable () -> [String], news: @escaping @MainActor () -> Void) {
        guard errand == nil else { return }
        let work = CatalogueErrand(tell: { answers in
            try await EngineQuestion.ask("catalogue", Call(answers: answers, books: await books()), library: library, as: CatalogueErrand.Told.self)
        }, ask: { question in
            guard let address = OpenLibrary.numbers(question.query) else { throw URLError(.badURL) }
            return String(decoding: try await web.data(at: address, isKept: false), as: UTF8.self)
        })
        errand = Task { [weak self] in
            var outcome: CatalogueErrand.Outcome?
            do { outcome = try await work.run() } catch { Self.log.error("the librarians' numbers failed: \(error.localizedDescription, privacy: .public)") }
            if let trouble = outcome?.trouble {
                Self.log.error("\(outcome?.left ?? 0) books wait for their numbers: \(trouble.localizedDescription, privacy: .public)")
            }
            guard !Task.isCancelled else { return }
            self?.errand = nil
            if outcome?.hasNews == true { news() }
        }
    }

    func stop() {
        errand?.cancel()
        errand = nil
    }
}
