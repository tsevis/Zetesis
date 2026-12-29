import Foundation
import os

/// The books that were in the shop window already, by topic, kept per library: the next ones are others.
/// They are kept by title and author too, because the same work is found under other entries another day.
enum SeenBooks {
    private static let key = "windowSeenBooks"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "window")

    static func load(for library: URL) -> [String: [WindowBook]] { all()[id(of: library)] ?? [:] }

    static func save(_ books: [String: [WindowBook]], for library: URL) {
        let lists = all().merging([id(of: library): books.filter { !$0.value.isEmpty }]) { _, new in new }
        do {
            try UserDefaults.standard.set(JSONEncoder().encode(lists), forKey: key)
        } catch {
            log.error("the books seen were not kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func all() -> [String: [String: [WindowBook]]] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        do {
            return try JSONDecoder().decode([String: [String: [WindowBook]]].self, from: data)
        } catch {
            log.error("the books seen were not read: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
    }

    private static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }
}
