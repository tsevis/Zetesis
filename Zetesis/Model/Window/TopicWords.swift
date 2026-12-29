import Foundation

/// The words of the library's titles: which ones tell a topic from the others.
struct TopicWords: Sendable {
    /// A title of the library, and the topic its book is filed under.
    struct Title: Sendable {
        let text: String, topic: String
    }

    static let asked = 3
    private static let shortest = 4, leastBooks = 3
    /// A word is asked about when it tells the topic at least so well as the best one, in proportion.
    private static let worthAsking = 0.35
    /// A defining word is in so many of the topic's titles, and so many times more often than in the whole library.
    private static let definingShare = 0.35, definingLift = 6.0
    private static let common: Set<String> = [
        "about", "and", "best", "book", "books", "edition", "from", "guide", "handbook", "history", "into", "introduction", "over", "that",
        "the", "their", "this", "vol", "volume", "with", "your", "avec", "dans", "pour", "les", "des", "und", "der", "die", "das", "della", "delle",
    ]

    private struct Counts: Sendable {
        var titles = 0
        var words: [String: Int] = [:]

        mutating func add(_ some: Set<String>) {
            titles += 1
            for word in some { words[word, default: 0] += 1 }
        }
    }

    private let library: Counts
    private let topics: [String: Counts]
    /// How each word is written most often: "mosaics" for "mosaic".
    private let written: [String: String]

    /// Copies of a book count once: seven files of one title are no seven books.
    init(_ titles: some Sequence<Title>) {
        var seen: Set<[String]> = [], library = Counts(), topics: [String: Counts] = [:], forms: [String: [String: Int]] = [:]
        for title in titles where seen.insert([title.topic, WindowBook.plain(title.text)]).inserted {
            let all = Self.split(title.text)
            for form in all { forms[Self.singular(form), default: [:]][form, default: 0] += 1 }
            let words = Set(all.map(Self.singular))
            library.add(words)
            topics[title.topic, default: Counts()].add(words)
        }
        (self.library, self.topics) = (library, topics)
        written = forms.compactMapValues { $0.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key }
    }

    /// The words that tell a topic from the rest of the library, the most telling first, as they are written most often.
    func telling(_ topic: String) -> [String] {
        guard let here = topics[topic] else { return [] }
        let ranked = here.words.filter { $0.value >= Self.leastBooks }
            .map { word, count in (word: word, score: Double(count) * log(lift(of: word, in: here))) }
            .filter { $0.score > 0 }.sorted { ($0.score, $1.word) > ($1.score, $0.word) }
        guard let best = ranked.first?.score else { return [] }
        return ranked.prefix(Self.asked).filter { $0.score >= best * Self.worthAsking }.map { written[$0.word] ?? $0.word }
    }

    /// What to ask about a topic: the headings its name stands for. The words of its titles are asked only where no
    /// heading is known: they are as good as the shelf, and a shelf of the wrong books would ask for more of them.
    func asking(about topic: String, headings: [String]) -> [String] { headings.isEmpty ? telling(topic) : headings }

    /// The words that make the topic, as "mosaic" makes one of mosaics: most topics have none.
    func defining(_ topic: String) -> Set<String> {
        guard let here = topics[topic] else { return [] }
        return Set(here.words.filter { word, count in
            count >= Self.leastBooks && Double(count) / Double(here.titles) >= Self.definingShare && lift(of: word, in: here) >= Self.definingLift
        }.keys)
    }

    /// The topic whose titles have the words of this one (naive Bayes); nil where they say nothing.
    func likeliest(for title: String) -> String? {
        let known = Self.words(title).filter { library.words[$0, default: 0] > 1 }
        guard !known.isEmpty, library.titles > 0 else { return nil }
        let all = Double(library.titles)
        let scores = topics.mapValues { here in
            known.reduce(0.5 * log(Double(here.titles) / all)) { sum, word in
                let usual = Double(library.words[word, default: 1]) / all
                return sum + log((Double(here.words[word, default: 0]) + 2 * usual) / (Double(here.titles) + 2) / usual)
            }
        }
        return scores.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    private func lift(of word: String, in here: Counts) -> Double {
        let share = Double(here.words[word, default: 0]) / Double(max(here.titles, 1))
        let usual = Double(library.words[word, default: 1]) / Double(max(library.titles, 1))
        return share / usual
    }

    /// The words of a text in their plain form, without the commonest.
    static func words(_ text: String) -> Set<String> { Set(split(text).map(singular)) }

    /// A word in the forms a catalogue may have it in: "mosaic", "mosaics".
    static func forms(of word: String) -> [String] {
        let plain = word.lowercased(), one = singular(plain)
        return one == plain ? [plain, plain + "s"] : [one, plain]
    }

    private static func split(_ text: String) -> Set<String> {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        return Set(plain.split { !$0.isLetter }.map(String.init).filter { $0.count >= shortest && !common.contains($0) })
    }

    private static func singular(_ word: String) -> String {
        guard word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us"), !word.hasSuffix("is"), word.count > shortest else { return word }
        return word.hasSuffix("ies") ? word.dropLast(3) + "y" : String(word.dropLast())
    }
}
