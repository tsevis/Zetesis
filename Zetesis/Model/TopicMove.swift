import Foundation

/// One book's move to a topic, as the engine reads it (EngineSwift/SetTopic.swift).
struct TopicMove: Codable, Hashable, Sendable {
    let key: String
    let topic: String
    /// The topic is still a guess: nobody chose or confirmed it.
    let auto: Bool
    /// The book stays in its topic, which has another name: a guess is still what it was.
    var isRename = false

    /// The moves that rename `topic` (or merge it into another).
    static func renaming(_ topic: String, to name: String, books: [Book]) -> [TopicMove] {
        books.filter { $0.topic == topic }.map { TopicMove(key: $0.key, topic: name, auto: $0.autoTopic, isRename: true) }
    }

    /// The moves that put `books` back where they are now.
    static func restoring(_ books: [Book]) -> [TopicMove] {
        books.map { TopicMove(key: $0.key, topic: $0.topic, auto: $0.autoTopic) }
    }

    /// The moves that empty `topic`: each book goes where the vote is clear, the rest become unsorted.
    static func dissolving(_ topic: String, books: [Book], advice: [TopicAdvice],
                           unsorted: String) -> [TopicMove] {
        let clear = Dictionary(uniqueKeysWithValues: advice.filter(\.isClear).map { ($0.book, $0.choices.first?.topic) })
        return books.filter { $0.topic == topic }.map { book in
            TopicMove(key: book.key, topic: (clear[book.id] ?? nil) ?? unsorted, auto: true)
        }
    }
}
