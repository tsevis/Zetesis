import Foundation

/// The papers of a course as they stand on the board: each part on a ledge of its own, or on more when one is too short.
struct CourseShelves: Equatable, Sendable {
    struct Shelf: Equatable, Identifiable, Sendable {
        let part: Course.Part
        /// Whether the part begins here, and its name stands over it.
        let isFirst: Bool
        let papers: [Int64]
        var id: Int64 { papers[0] }
    }

    enum Step: Sendable {
        case left, right, up, down
    }

    let shelves: [Shelf]

    /// `across` is how many papers a ledge holds.
    init(_ course: Course, parts: [Course.Part], across: Int) {
        let across = max(across, 1)
        shelves = parts.flatMap { part in
            let papers = course.papers[part] ?? []
            return stride(from: 0, to: papers.count, by: across).map { start in
                Shelf(part: part, isFirst: start == 0, papers: Array(papers[start..<min(start + across, papers.count)]))
            }
        }
    }

    func shelf(of paper: Int64) -> Shelf? { shelves.first { $0.papers.contains(paper) } }

    /// The paper the arrows lead to; from nowhere, the first one.
    func neighbour(of paper: Int64?, _ step: Step) -> Int64? {
        guard let paper, let index = shelves.firstIndex(where: { $0.papers.contains(paper) }),
              let place = shelves[index].papers.firstIndex(of: paper) else { return shelves.first?.id }
        switch step {
        case .left: return place > 0 ? shelves[index].papers[place - 1] : index > 0 ? shelves[index - 1].papers.last : nil
        case .right: return place + 1 < shelves[index].papers.count ? shelves[index].papers[place + 1] : under(index, 0)
        case .up: return index > 0 ? nearest(place, on: shelves[index - 1]) : nil
        case .down: return under(index, place)
        }
    }

    private func under(_ index: Int, _ place: Int) -> Int64? {
        shelves.indices.contains(index + 1) ? nearest(place, on: shelves[index + 1]) : nil
    }

    private func nearest(_ place: Int, on shelf: Shelf) -> Int64 { shelf.papers[min(place, shelf.papers.count - 1)] }
}
