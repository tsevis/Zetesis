import Foundation

/// The works that several papers of the library cite and the library does not have.
struct MissingWorks {
    struct Work: Identifiable, Hashable, Sendable {
        let work: PaperCatalog.MissingWork
        /// The papers of the topic that cite it.
        let citing: [Int64]
        let isWanted: Bool
        var id: String { work.id }
    }

    let works: [PaperCatalog.MissingWork]
    let papers: Set<Int64>
    /// The topic of each paper.
    let topics: [Int64: String]
    let answers: [String: StudyRecord.Answer]

    /// Those the topic's own papers cite, without the ones the person said no to: the wanted first, then the most cited.
    func standing(topic: String) -> [Work] {
        let found = works.compactMap { work -> Work? in
            let answer = answers[work.id], citing = work.by.filter { papers.contains($0) && topics[$0] == topic }
            return answer == .no || citing.isEmpty ? nil : Work(work: work, citing: citing, isWanted: answer == .wanted)
        }
        let ranked = found.sorted { ($0.citing.count, $1.id) > ($1.citing.count, $0.id) }
        return ranked.filter(\.isWanted) + ranked.filter { !$0.isWanted }
    }
}
