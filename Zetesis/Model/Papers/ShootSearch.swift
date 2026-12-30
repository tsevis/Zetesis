import Foundation

/// Asks the catalogue which papers grew from those of the library.
struct ShootSearch: Sendable {
    struct Answer: Sendable {
        let shoots: [Shoot]
        /// How many of the library's papers the catalogue knows.
        let known: Int
        /// What the service said when it did not answer. What was found until then stays.
        let trouble: String?
    }

    /// A paper that more works cite is left out of the questions, or its followers would fill every page. Where another
    /// brings a work, the tie to it counts all the same.
    private static let giant = 3000
    /// Of the works that cite fifty papers, so many pages of the newest.
    private static let mostPages = 5
    /// How much of the way is told as gone once the library's papers are found.
    private static let halfway = 0.4

    let ask: @Sendable (URL) async throws -> Data

    /// - Parameter told: hears how far it is, from 0 to 1.
    func look(for seeds: [NewShoots.Seed], owned: NewShoots.Owned, since year: Int, told: @MainActor @Sendable (Double) -> Void) async -> Answer {
        var trouble: String?
        let found = await find(seeds, &trouble) { await told($0 * Self.halfway) }
        let known = NewShoots.known(among: found, of: seeds)
        let asked = found.filter { known[$0.id] != nil && $0.citedBy <= Self.giant }.sorted { $0.citedBy < $1.citedBy }.map(\.id)
        let works = await citing(asked.unique, since: year, &trouble) { await told(Self.halfway + $0 * (1 - Self.halfway)) }
        let shoots = await filled(NewShoots.chosen(among: works, known: known, owned: owned))
        return Answer(shoots: shoots, known: Set(known.values).count, trouble: trouble)
    }

    /// The library's papers in the catalogue: by their numbers, and those it did not find so by their titles.
    private func find(_ seeds: [NewShoots.Seed], _ trouble: inout String?, told: (Double) async -> Void) async -> [OpenAlex.Work] {
        var found: [OpenAlex.Work] = []
        for batch in seeds.map(\.number).filter({ !$0.isEmpty }).batches(of: OpenAlex.mostNumbers) {
            found += await page(OpenAlex.numbers(batch), &trouble)?.works ?? []
        }
        let known = Set(NewShoots.known(among: found, of: seeds).values)
        let titles = seeds.filter { !known.contains($0.key) && NewShoots.canBeAskedByTitle($0) }.map(\.title).batches(of: OpenAlex.mostTitles)
        for (n, batch) in titles.enumerated() {
            found += await page(OpenAlex.titles(batch), &trouble)?.works ?? []
            await told(Double(n + 1) / Double(titles.count))
        }
        return found
    }

    private func citing(_ ids: [String], since year: Int, _ trouble: inout String?, told: (Double) async -> Void) async -> [OpenAlex.Work] {
        let batches = ids.batches(of: OpenAlex.mostNumbers)
        var works: [String: OpenAlex.Work] = [:]
        for (n, batch) in batches.enumerated() {
            for number in 1...Self.mostPages {
                guard let page = await page(OpenAlex.citing(batch, since: year, page: number), &trouble) else { break }
                works.merge(page.works.map { ($0.id, $0) }) { first, _ in first }
                if number * OpenAlex.pageSize >= page.count { break }
            }
            await told(Double(n + 1) / Double(batches.count))
        }
        return Array(works.values)
    }

    /// Without this they have no authors and no abstract, but they are still worth showing.
    private func filled(_ shoots: [Shoot]) async -> [Shoot] {
        guard !shoots.isEmpty else { return [] }
        var trouble: String?
        let works = await page(OpenAlex.details(shoots.map(\.work)), &trouble)?.works ?? []
        let byID = Dictionary(works.map { ($0.id, $0) }) { first, _ in first }
        return shoots.map { shoot in byID[shoot.work].map(shoot.filled) ?? shoot }
    }

    /// Nil when the service did not answer, and from then on: it is not asked again after it said no.
    private func page(_ address: URL?, _ trouble: inout String?) async -> OpenAlex.Page? {
        guard trouble == nil, !Task.isCancelled, let address else { return nil }
        do {
            return try await OpenAlex.page(ask(address))
        } catch {
            trouble = error.localizedDescription
            return nil
        }
    }
}

private extension Array {
    func batches(of size: Int) -> [[Element]] { stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) } }
}

private extension Array where Element: Hashable {
    var unique: [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
