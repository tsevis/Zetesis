import Foundation

/// What the person taught the shop window about each topic, kept per library.
enum LessonStore {
    static func load(for library: URL) -> [String: TopicLessons] { DecisionStore.standard.loadJSON(.lessons, for: library) ?? [:] }

    static func save(_ lessons: [String: TopicLessons], for library: URL) {
        DecisionStore.standard.keepJSON(lessons.filter { !$0.value.isEmpty }, as: .lessons, for: library)
    }
}
