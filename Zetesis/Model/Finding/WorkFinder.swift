import Foundation

/// What the person looks for in the catalogues of the internet. Only its words are sent.
struct WorkQuestion: Equatable, Sendable {
    enum Field: String, CaseIterable, Identifiable, Sendable {
        case topic, title, author
        var id: Self { self }
    }

    /// In small letters, without signs: the catalogues would take NOT, a bar or a colon as orders.
    let words: String
    let field: Field

    private static let mostWords = 20, longestWord = 40

    init(_ text: String, in field: Field) {
        words = text.lowercased().split { !$0.isLetter && !$0.isNumber }.prefix(Self.mostWords).map { $0.prefix(Self.longestWord) }.joined(separator: " ")
        self.field = field
    }

    var isEmpty: Bool { words.isEmpty }
    var openLibrary: URL? { isEmpty ? nil : OpenLibrary.find(words, in: field) }
    var openAlex: URL? { isEmpty ? nil : OpenAlex.find(words, in: field) }
}

/// Asks the catalogues what there is: books from Open Library, papers and some books from OpenAlex.
struct WorkFinder: Sendable {
    struct Answer: Equatable, Sendable {
        var books: [FoundWork] = [], papers: [FoundWork] = []
        /// What a catalogue said when it did not answer.
        var troubles: [String] = []

        var isEmpty: Bool { books.isEmpty && papers.isEmpty }
    }

    let ask: @Sendable (URL) async throws -> Data

    /// One catalogue that does not answer does not keep the other out.
    func look(for question: WorkQuestion) async -> Answer {
        async let library = answer(of: "Open Library", to: question.openLibrary, read: OpenLibrary.works)
        async let alex = answer(of: "OpenAlex", to: question.openAlex) { try OpenAlex.page($0).works.map { FoundWork($0) } }
        let (first, second) = await (library, alex)
        let works = Self.once(first.works + second.works)
        return Answer(books: works.filter { $0.kind == .book }, papers: works.filter { $0.kind == .paper },
                      troubles: [first.trouble, second.trouble].compactMap(\.self))
    }

    private func answer(of name: String, to address: URL?, read: @Sendable (Data) throws -> [FoundWork]) async -> (works: [FoundWork], trouble: String?) {
        guard let address else { return ([], nil) }
        do {
            return (try read(await ask(address)), nil)
        } catch {
            return ([], "\(name): \(error.localizedDescription)")
        }
    }

    /// Each work as the first catalogue that knows it has it.
    private static func once(_ works: [FoundWork]) -> [FoundWork] {
        works.reduce(into: [(work: FoundWork, known: FoundWork.Known)]()) { kept, work in
            let known = FoundWork.Known(work)
            if !kept.contains(where: { $0.work.kind == work.kind && $0.known.isExactly(known) }) { kept.append((work, known)) }
        }.map(\.work)
    }
}
