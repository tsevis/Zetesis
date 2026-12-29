import Foundation

/// The works that several papers of the library rest on and the library does not have.
struct MissingRoots {
    struct Root: Identifiable, Hashable, Sendable {
        let work: PaperCatalog.MissingWork
        /// The papers that cite it, of those asked about.
        let citing: [Int64]
        let isWanted: Bool
        var id: String { work.id }
    }

    let works: [PaperCatalog.MissingWork]
    let papers: Set<Int64>
    /// The topic of each paper.
    let topics: [Int64: String]
    let answers: [String: StudyRecord.Answer]

    /// Those most cited first, without the ones the person said no to. A topic has the works its own papers cite.
    func standing(topic: String?, onlyWanted: Bool, find: String) -> [Root] {
        let roots = works.compactMap { work -> Root? in
            let answer = answers[work.id]
            guard answer != .no, !onlyWanted || answer == .wanted, PaperList.has(find, in: [work.title, work.author, work.year]) else { return nil }
            let citing = work.by.filter { papers.contains($0) && (topic == nil || topics[$0] == topic) }
            return citing.isEmpty ? nil : Root(work: work, citing: citing, isWanted: answer == .wanted)
        }
        return roots.sorted { ($0.citing.count, $1.id) > ($1.citing.count, $0.id) }
    }
}
