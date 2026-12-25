import Foundation
import Observation
import os

/// The sky of the library: made off the main thread, and again when the books or the report change.
@MainActor @Observable
final class GalaxyDesk {
    /// What a sky was made from.
    struct Stamp: Equatable, Sendable {
        let library: URL
        let books: Int
        let report: Int
    }

    private(set) var sky = Sky.empty
    private(set) var isMaking = false
    /// The books were placed by what they say; without their vectors they stand by topic.
    private(set) var hasMeaning = true
    @ObservationIgnored private var made: Stamp?
    @ObservationIgnored private var round = 0
    private nonisolated static let log = Logger(subsystem: "com.tsevis.zetesis", category: "galaxy")

    func clear() {
        round += 1
        (sky, isMaking, hasMeaning, made) = (.empty, false, true, nil)
    }

    func make(for stamp: Stamp, books: [Book], topics: [String], report: LibraryReport) {
        guard stamp != made else { return }
        made = stamp
        round += 1
        let mine = round
        isMaking = true
        let vectors = LibraryLocation.bookVectors(for: stamp.library)
        Task {
            let (sky, meaning) = await Task.detached(priority: .userInitiated) { () -> (Sky, Bool) in
                let matrix = Self.matrix(vectors, books: books)
                return (SkyMaker.make(books: books, topics: topics, report: report, matrix: matrix), matrix != nil)
            }.value
            guard mine == round else { return }
            (self.sky, hasMeaning, isMaking) = (sky, meaning, false)
        }
    }

    private nonisolated static func matrix(_ vectors: URL?, books: [Book]) -> VectorMatrix? {
        guard let vectors else { return nil }
        do {
            let block = try BookVectorStore.load(vectors, books: books)
            return block.ids.isEmpty ? nil : VectorMatrix(block)
        } catch {
            log.error("the books' vectors could not be read: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
