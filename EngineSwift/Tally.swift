import Foundation

/// A dictionary that keeps the order its keys came in, as Python's do: which of two equals is named often hangs on it.
struct Ordered<Key: Hashable, Value> {
    private(set) var keys: [Key] = [], values: [Value] = []
    private var places: [Key: Int] = [:]

    var isEmpty: Bool { keys.isEmpty }
    var count: Int { keys.count }
    var pairs: Zip2Sequence<[Key], [Value]> { zip(keys, values) }

    subscript(key: Key) -> Value? { places[key].map { values[$0] } }

    func holds(_ key: Key) -> Bool { places[key] != nil }

    /// Changes a value where it is, without a copy.
    mutating func change(_ key: Key, _ body: (inout Value) -> Void) { if let place = places[key] { body(&values[place]) } }

    subscript(key: Key, default missing: @autoclosure () -> Value) -> Value {
        get { places[key].map { values[$0] } ?? missing() }
        _modify {
            let place: Int
            if let known = places[key] { place = known } else {
                place = keys.count
                places[key] = place
                keys.append(key)
                values.append(missing())
            }
            yield &values[place]
        }
    }
}

extension Ordered where Value: Comparable {
    /// The first of the largest (max() of Python).
    var largest: (key: Key, value: Value)? {
        guard var best = values.indices.first else { return nil }
        for n in values.indices where values[n] > values[best] { best = n }
        return (keys[best], values[best])
    }

    /// Counter.most_common(): the largest first, equal ones in the order they came.
    var byValue: [(key: Key, value: Value)] {
        values.indices.sorted { (values[$1], $0) < (values[$0], $1) }.map { (keys[$0], values[$0]) }
    }
}

extension Sequence where Element: Hashable {
    /// Counter()
    var tally: Ordered<Element, Int> { reduce(into: Ordered()) { $0[$1, default: 0] += 1 } }

    /// Each once, in the order they came.
    var distinct: [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

extension Sequence where Element == Letters {
    /// The one given most often, of those that say something.
    var mostCommon: Letters { filter { !$0.isEmpty }.tally.largest?.key ?? [] }
}

/// Python's arithmetic, to the last bit.
enum PythonMath {
    /// sum() of fractions, which keeps what each addition loses (Neumaier).
    static func sum(_ numbers: some Sequence<Double>) -> Double {
        var total = 0.0, lost = 0.0
        for number in numbers {
            let next = total + number
            lost += abs(total) >= abs(number) ? (total - next) + number : (number - next) + total
            total = next
        }
        return lost != 0 && lost.isFinite ? total + lost : total
    }

    /// statistics.median
    static func median(_ numbers: [Double]) -> Double {
        let sorted = numbers.sorted(), middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// The first of statistics.quantiles(numbers, n=parts), of two numbers or more.
    static func firstQuantile(_ numbers: [Double], of parts: Int) -> Double {
        let sorted = numbers.sorted(), all = sorted.count + 1
        let place = min(max(all / parts, 1), sorted.count - 1), rest = Double(all - place * parts)
        return (sorted[place - 1] * (Double(parts) - rest) + sorted[place] * rest) / Double(parts)
    }
}
