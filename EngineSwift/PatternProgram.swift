/// A pattern as steps, and the machine that follows them: it tries the ways a text may match in the order that Python
/// does, so that of several it finds the same one.
final class PatternProgram: @unchecked Sendable {
    fileprivate struct Step {
        enum Kind { case letter, split, jump, mark, lineStart, textStart, lineEnd, textEnd, edge, notEdge, run, lazyRun, look, looked, done }
        let kind: Kind
        /// letter, runs: its set. split: where to go first, and `b` next. jump: where to. mark: which place it notes.
        /// look: where to go on, and `b` how far back it begins, `c` whether it must not match.
        var a = 0
        /// runs: the fewest and the most.
        var b = 0, c = 0
        /// runs: the set of what must follow. split: of what the first way can begin with. -1 when anything may.
        var next = -1
    }

    fileprivate let steps: UnsafeMutableBufferPointer<Step>, sets: UnsafeMutableBufferPointer<LetterSet>
    /// What a match must begin with; nil when it may be empty.
    fileprivate let first: LetterSet?
    fileprivate let places: Int
    let names: [String: Int]

    init(_ pattern: String, ignoresCase: Bool) {
        var parser = PatternParser(pattern, ignoresCase: ignoresCase)
        let whole = parser.parse()
        var made = PatternWriter()
        made.write(whole)
        made.steps.append(Step(kind: .done))
        made.lookPastRuns()
        steps = .allocate(capacity: made.steps.count)
        _ = steps.initialize(from: made.steps)
        sets = .allocate(capacity: made.sets.count)
        _ = sets.initialize(from: made.sets)
        let begins = whole.beginnings
        first = begins.isPassable ? nil : .any(of: begins.sets)
        (places, names) = (2 * parser.groups, parser.names)
    }

    deinit {
        steps.deinitialize()
        steps.deallocate()
        sets.deinitialize()
        sets.deallocate()
    }

    private struct PatternWriter {
        var steps: [Step] = [], sets: [LetterSet] = []

        private mutating func number(of set: LetterSet) -> Int { sets.append(set); return sets.count - 1 }

        private mutating func beginning(of part: PatternPart) -> Int {
            let begins = part.beginnings
            return begins.isPassable ? -1 : number(of: .any(of: begins.sets))
        }

        mutating func write(_ part: PatternPart) {
            switch part {
            case .letter(let set): steps.append(Step(kind: .letter, a: number(of: set)))
            case .sequence(let parts): parts.forEach { write($0) }
            case .choice(let parts): write(choice: parts)
            case .group(let number, let part):
                steps.append(Step(kind: .mark, a: 2 * number))
                write(part)
                steps.append(Step(kind: .mark, a: 2 * number + 1))
            case .repeated(.letter(let set), let least, let most, let isLazy):
                steps.append(Step(kind: isLazy ? .lazyRun : .run, a: number(of: set), b: least, c: most))
            case .repeated(let part, let least, let most, let isLazy): write(part, least: least, most: most, isLazy: isLazy)
            case .look(let part, let isAhead, let isNegated):
                guard let back = isAhead ? 0 : part.width else { preconditionFailure("a look back of no fixed length") }
                let here = steps.count
                steps.append(Step(kind: .look, b: back, c: isNegated ? 1 : 0))
                write(part)
                steps.append(Step(kind: .looked))
                steps[here].a = steps.count
            case .start(let everyLine): steps.append(Step(kind: everyLine ? .lineStart : .textStart))
            case .end(let everyLine): steps.append(Step(kind: everyLine ? .lineEnd : .textEnd))
            case .edge(let isNegated): steps.append(Step(kind: isNegated ? .notEdge : .edge))
            }
        }

        private mutating func write(choice parts: [PatternPart]) {
            var exits: [Int] = []
            for part in parts.dropLast() {
                let fork = steps.count
                steps.append(Step(kind: .split, a: fork + 1, next: beginning(of: part)))
                write(part)
                exits.append(steps.count)
                steps.append(Step(kind: .jump))
                steps[fork].b = steps.count
            }
            write(parts[parts.count - 1])
            for exit in exits { steps[exit].a = steps.count }
        }

        private mutating func write(_ part: PatternPart, least: Int, most: Int, isLazy: Bool) {
            precondition(!part.beginnings.isPassable, "a repeated part that may be empty")
            for _ in 0..<least { write(part) }
            let begins = isLazy ? -1 : beginning(of: part)
            func fork(at here: Int, past end: Int) { (steps[here].a, steps[here].b) = isLazy ? (end, here + 1) : (here + 1, end) }
            if most == PatternParser.endless {
                let here = steps.count
                steps.append(Step(kind: .split, next: begins))
                write(part)
                steps.append(Step(kind: .jump, a: here))
                fork(at: here, past: steps.count)
                return
            }
            var forks: [Int] = []
            for _ in least..<most {
                forks.append(steps.count)
                steps.append(Step(kind: .split, next: begins))
                write(part)
            }
            for here in forks { fork(at: here, past: steps.count) }
        }

        /// A run gives letters back only down to where what follows it can begin.
        mutating func lookPastRuns() {
            for n in steps.indices where steps[n].kind == .run || steps[n].kind == .lazyRun {
                var seen = Set<Int>()
                guard let next = letters(at: n + 1, &seen), !next.isEmpty else { continue }
                steps[n].next = next.count == 1 ? next[0] : number(of: .any(of: next.map { sets[$0] }))
            }
        }

        /// The sets of the letters that must come from this step on; nil when none need to.
        private func letters(at n: Int, _ seen: inout Set<Int>) -> [Int]? {
            guard seen.insert(n).inserted else { return [] }
            let step = steps[n]
            switch step.kind {
            case .letter: return [step.a]
            case .mark: return letters(at: n + 1, &seen)
            case .jump: return letters(at: step.a, &seen)
            case .run, .lazyRun:
                if step.b > 0 { return [step.a] }
                return letters(at: n + 1, &seen).map { [step.a] + $0 }
            case .split:
                guard let one = letters(at: step.a, &seen), let other = letters(at: step.b, &seen) else { return nil }
                return one + other
            case .lineStart, .textStart, .lineEnd, .textEnd, .edge, .notEdge, .look, .looked, .done: return nil
            }
        }
    }
}

/// One text being matched.
struct PatternRun {
    private struct Way {
        enum Kind { case branch, shorter, longer, place }
        let kind: Kind, step: Int, at: Int, limit: Int
    }

    private let program: PatternProgram, text: UnsafeBufferPointer<Unicode.Scalar>, mustEnd: Bool
    private(set) var places: [Int]
    private var ways: [Way] = []

    init(_ program: PatternProgram, _ text: UnsafeBufferPointer<Unicode.Scalar>, mustEnd: Bool = false) {
        (self.program, self.text, self.mustEnd) = (program, text, mustEnd)
        places = Array(repeating: -1, count: program.places)
    }

    /// The first match that begins at `start` or after it.
    mutating func search(from start: Int) -> Bool {
        var at = start
        if let first = program.first {
            while at < text.count {
                if first.contains(text[at]), matches(at: at) { return true }
                at += 1
            }
            return false
        }
        while at <= text.count {
            if matches(at: at) { return true }
            at += 1
        }
        return false
    }

    mutating func matches(at start: Int) -> Bool {
        for n in places.indices { places[n] = -1 }
        guard let end = follow(from: 0, at: start) else { return false }
        (places[0], places[1]) = (start, end)
        return true
    }

    private func isWord(_ at: Int) -> Bool {
        guard at >= 0, at < text.count else { return false }
        return text[at] == "_" || text[at].traits.contains(.alphanumeric)
    }

    /// Follows the steps; where a match ends, or nil. Ways left untried by it are forgotten.
    private mutating func follow(from first: Int, at start: Int) -> Int? {
        let base = ways.count, steps = program.steps, sets = program.sets, count = text.count
        var step = first, at = start
        while true {
            let here = steps[step]
            var isGood = true
            switch here.kind {
            case .letter:
                isGood = at < count && sets[here.a].contains(text[at])
                at += 1
                step += 1
            case .split:
                if here.next >= 0, at >= count || !sets[here.next].contains(text[at]) {
                    step = here.b
                } else {
                    ways.append(Way(kind: .branch, step: here.b, at: at, limit: 0))
                    step = here.a
                }
            case .jump: step = here.a
            case .mark:
                ways.append(Way(kind: .place, step: here.a, at: places[here.a], limit: 0))
                places[here.a] = at
                step += 1
            case .lineStart: isGood = at == 0 || text[at - 1] == "\n"; step += 1
            case .textStart: isGood = at == 0; step += 1
            case .lineEnd: isGood = at == count || text[at] == "\n"; step += 1
            case .textEnd: isGood = at == count || (at == count - 1 && text[at] == "\n"); step += 1
            case .edge: isGood = isWord(at - 1) != isWord(at); step += 1
            case .notEdge: isGood = isWord(at - 1) == isWord(at); step += 1
            case .run:
                let most = here.c < count - at ? at + here.c : count
                var end = at
                while end < most, sets[here.a].contains(text[end]) { end += 1 }
                ways.append(Way(kind: .shorter, step: step, at: end + 1, limit: at + here.b))
                isGood = false
            case .lazyRun:
                let least = at + here.b
                while at < least, at < count, sets[here.a].contains(text[at]) { at += 1 }
                if at == least {
                    let most = here.c < count - least + here.b ? least - here.b + here.c : count
                    ways.append(Way(kind: .longer, step: step, at: at, limit: most))
                }
                isGood = false
            case .look:
                let from = at - here.b, isThere = from >= 0 && follow(from: step + 1, at: from) != nil
                isGood = isThere != (here.c == 1)
                step = here.a
            case .looked:
                ways.removeSubrange(base...)
                return at
            case .done:
                if !mustEnd || at == count {
                    ways.removeSubrange(base...)
                    return at
                }
                isGood = false
            }
            if isGood { continue }
            guard let other = nextWay(above: base) else { return nil }
            (step, at) = other
        }
    }

    private mutating func nextWay(above base: Int) -> (step: Int, at: Int)? {
        while ways.count > base, let way = ways.popLast() {
            switch way.kind {
            case .place: places[way.step] = way.at
            case .branch: return (way.step, way.at)
            case .shorter:
                let next = program.steps[way.step].next
                var end = way.at - 1
                if next >= 0 { while end >= way.limit, end >= text.count || !program.sets[next].contains(text[end]) { end -= 1 } }
                guard end >= way.limit else { continue }
                if end > way.limit { ways.append(Way(kind: .shorter, step: way.step, at: end, limit: way.limit)) }
                return (way.step + 1, end)
            case .longer:
                if way.at < way.limit, program.sets[program.steps[way.step].a].contains(text[way.at]) {
                    ways.append(Way(kind: .longer, step: way.step, at: way.at + 1, limit: way.limit))
                }
                return (way.step + 1, way.at)
            }
        }
        return nil
    }
}
