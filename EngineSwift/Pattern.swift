/// A regular expression that means to the letter what it means to Python's re. The engine's rules for titles, names and
/// citations are written as such, and the two engines must find the same; those of macOS (ICU) take other characters for
/// words, spaces and capitals.
struct Pattern: Sendable {
    private let program: PatternProgram

    init(_ pattern: String, ignoresCase: Bool = false) { program = PatternProgram(pattern, ignoresCase: ignoresCase) }

    struct Match {
        let text: Letters
        fileprivate let places: [Int], names: [String: Int]

        var start: Int { places[0] }
        var end: Int { places[1] }
        func place(_ group: Int) -> Range<Int>? { places[2 * group] < 0 ? nil : places[2 * group]..<places[2 * group + 1] }
        func place(_ name: String) -> Range<Int>? { names[name].flatMap(place) }
        /// What a group took; nil when it had no part in the match.
        subscript(group: Int) -> Letters? { place(group).map { Letters(text[$0]) } }
        /// The text before the match and after it.
        var before: Letters { Letters(text[..<start]) }
        var after: Letters { Letters(text[end...]) }
    }

    private func run(_ text: Letters, mustEnd: Bool = false, _ find: (inout PatternRun) -> Bool) -> Match? {
        text.withUnsafeBufferPointer { here in
            var run = PatternRun(program, here, mustEnd: mustEnd)
            return find(&run) ? Match(text: text, places: run.places, names: program.names) : nil
        }
    }

    func search(_ text: Letters) -> Match? { run(text) { $0.search(from: 0) } }
    func isIn(_ text: Letters) -> Bool { search(text) != nil }
    func match(_ text: Letters) -> Match? { run(text) { $0.matches(at: 0) } }
    func begins(_ text: Letters) -> Bool { match(text) != nil }
    func fullMatch(_ text: Letters) -> Match? { run(text, mustEnd: true) { $0.matches(at: 0) } }

    /// finditer()
    func matches(in text: Letters) -> [Match] {
        text.withUnsafeBufferPointer { here in
            var run = PatternRun(program, here), found: [Match] = [], at = 0
            while at <= here.count, run.search(from: at) {
                found.append(Match(text: text, places: run.places, names: program.names))
                at = run.places[1] > run.places[0] ? run.places[1] : run.places[1] + 1
            }
            return found
        }
    }

    /// findall() of a pattern without groups. Only where each begins and ends is kept: it is asked of whole books.
    func places(in text: Letters) -> [Range<Int>] {
        text.withUnsafeBufferPointer { here in
            var run = PatternRun(program, here), found: [Range<Int>] = [], at = 0
            while at <= here.count, run.search(from: at) {
                found.append(run.places[0]..<run.places[1])
                at = run.places[1] > run.places[0] ? run.places[1] : run.places[1] + 1
            }
            return found
        }
    }

    func all(in text: Letters) -> [Letters] { places(in: text).map { Letters(text[$0]) } }

    /// sub(), with what each match becomes.
    func replacing(in text: Letters, atMost: Int = .max, _ made: (Match) -> Letters) -> Letters {
        let found = matches(in: text).prefix(atMost)
        if found.isEmpty { return text }
        var new: Letters = [], at = 0
        for match in found {
            new += text[at..<match.start]
            new += made(match)
            at = match.end
        }
        return new + text[at...]
    }

    func replacing(in text: Letters, with new: String) -> Letters {
        let new = new.letters
        return replacing(in: text) { _ in new }
    }

    /// split()
    func split(_ text: Letters) -> [Letters] {
        var parts: [Letters] = [], at = 0
        for match in places(in: text) {
            parts.append(Letters(text[at..<match.lowerBound]))
            at = match.upperBound
        }
        return parts + [Letters(text[at...])]
    }

    /// Text as a pattern that means only itself (re.escape).
    static func escaped(_ text: Letters) -> String {
        text.flatMap { $0.isASCII && !$0.traits.contains(.alphanumeric) && $0 != "_" ? ["\\", $0] : [$0] }.string
    }
}
