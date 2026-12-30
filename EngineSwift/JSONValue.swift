/// A JSON value that is written back as it was read: an object keeps the order of its keys, and a whole number
/// all its digits. Foundation's own does neither, and the engine's files are read by the Python engine too.
enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case integer(String)
    case double(Double)
    case text(ExactText)
    case array([JSONValue])
    case object(JSONObject)

    static func string(_ string: String) -> JSONValue { .text(ExactText(string)) }

    static func letters(_ letters: Letters) -> JSONValue { .string(letters.string) }
    static func strings(_ strings: [String]) -> JSONValue { .array(strings.map { .string($0) }) }
    static func number(_ number: some BinaryInteger) -> JSONValue { .integer(String(number)) }

    var string: String? { if case .text(let text) = self { text.string } else { nil } }
    var bool: Bool? { if case .bool(let bool) = self { bool } else { nil } }
    var array: [JSONValue]? { if case .array(let array) = self { array } else { nil } }
    var object: JSONObject? { if case .object(let object) = self { object } else { nil } }
    /// The strings of a list of nothing else.
    var strings: [String]? {
        guard let array else { return nil }
        let strings = array.compactMap(\.string)
        return strings.count == array.count ? strings : nil
    }
    /// Any number, whole or not.
    var number: Double? {
        switch self {
        case .integer(let digits): Double(digits)
        case .double(let double): double
        default: nil
        }
    }
    var integer: Int64? { if case .integer(let digits) = self { Int64(digits) } else { nil } }
}

/// Two objects are equal when they say the same, in whatever order.
struct JSONObject: Equatable, Sendable {
    private(set) var keys: [ExactText] = []
    private var values: [ExactText: JSONValue] = [:]

    init() {}

    init(_ pairs: [(ExactText, JSONValue)]) {
        for (key, value) in pairs { self[key] = value }
    }

    static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    /// A new key goes to the end; one that is there keeps its place.
    subscript(key: ExactText) -> JSONValue? {
        get { values[key] }
        set {
            if newValue == nil { keys.removeAll { $0 == key } } else if values[key] == nil { keys.append(key) }
            values[key] = newValue
        }
    }
}
