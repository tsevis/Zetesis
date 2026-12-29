import Foundation
import os

/// What the person taught the shop window about each topic, kept per library.
enum LessonStore {
    private static let key = "windowLessons"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "window")

    static func load(for library: URL) -> [String: TopicLessons] { all()[id(of: library)] ?? [:] }

    static func save(_ lessons: [String: TopicLessons], for library: URL) {
        let lists = all().merging([id(of: library): lessons.filter { !$0.value.isEmpty }]) { _, new in new }
        do {
            try UserDefaults.standard.set(JSONEncoder().encode(lists), forKey: key)
        } catch {
            log.error("the lessons were not kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func all() -> [String: [String: TopicLessons]] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        do {
            return try JSONDecoder().decode([String: [String: TopicLessons]].self, from: data)
        } catch {
            log.error("the lessons were not read: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
    }

    private static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }
}
