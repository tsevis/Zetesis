import Foundation

/// Moves books to topics (Engine/set_topic.py). The input is a JSON list of {"key", "topic", "auto", "isRename"};
/// "auto": false marks a topic a person chose or confirmed, and an empty topic means unsorted.
enum SetTopic {
    struct NotUnderstood: LocalizedError {
        let what: String
        var errorDescription: String? { "\(what) is not in the form expected; nothing was changed" }
    }

    /// The number of the rule a guess is made by (RULE in Engine/witnesses.py).
    private static let rule: JSONValue = .integer("1")
    private static let judgedFields: [ExactText] = ["rule", "numbered"]

    private struct Move {
        let key: ExactText, topic: String, isAutomatic: Bool, isRename: Bool

        init(_ value: JSONValue) throws {
            guard let move = value.object, let key = move["key"]?.string, let topic = move["topic"]?.string,
                  let auto = move["auto"]?.bool else { throw NotUnderstood(what: "a move") }
            (self.key, self.topic, isAutomatic, isRename) = (ExactText(key), topic.stripped, auto, move["isRename"]?.bool ?? false)
        }
    }

    static func run(_ input: Data, home: EngineHome) throws {
        guard let given = try JSONReader.read(input).array else { throw NotUnderstood(what: "the list of moves") }
        let moves = try given.map(Move.init)
        if moves.isEmpty { return }
        try home.supportFolder.makeFolder()
        try FileLock.holding(home.topicsLock) {
            let topics = try home.topics.isMissing() ? JSONObject() : JSONReader.read(home.topics.contents()).object
            guard let topics else { throw NotUnderstood(what: home.topics.text) }
            try SafeWrite.write(JSONWriter.write(.object(moved(topics, moves)), indent: 1), to: home.topics)
        }
    }

    /// topics with every move made, keeping each book's tags. An automatic one is the person's wish too and is not
    /// judged again; only in a topic that is renamed is a guess what it was.
    private static func moved(_ topics: JSONObject, _ moves: [Move]) throws -> JSONObject {
        var after = topics
        for move in moves {
            let before = try entry(of: move.key, in: topics)
            var entry = JSONObject([("topic", .string(move.topic)), ("tags", before["tags"] ?? .array([]))])
            if move.isAutomatic {
                let judged = move.isRename ? before : JSONObject([("rule", rule), ("numbered", .bool(true))])
                entry["auto"] = .bool(true)
                for field in judgedFields { entry[field] = judged[field] }
            }
            after[move.key] = .object(entry)
        }
        return after
    }

    private static func entry(of key: ExactText, in topics: JSONObject) throws -> JSONObject {
        guard let found = topics[key] else { return JSONObject() }
        guard let entry = found.object else { throw NotUnderstood(what: "the topic of a book") }
        return entry
    }
}
