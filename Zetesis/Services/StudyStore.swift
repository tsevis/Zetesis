import Foundation
import os

/// What the person decided in the Study, kept per library.
enum StudyStore {
    private static let key = "study"
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "study")

    static func load(for library: URL) -> StudyRecord {
        guard let kept = all()[id(of: library)] else { return StudyRecord() }
        do {
            return try JSONDecoder().decode(StudyRecord.self, from: kept)
        } catch {
            log.error("the trays could not be read: \(error.localizedDescription, privacy: .public)")
            return StudyRecord()
        }
    }

    static func save(_ record: StudyRecord, for library: URL) {
        do {
            let data = try JSONEncoder().encode(record)
            UserDefaults.standard.set(all().merging([id(of: library): data]) { _, new in new }, forKey: key)
        } catch {
            log.error("the trays could not be kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func all() -> [String: Data] { UserDefaults.standard.dictionary(forKey: key) as? [String: Data] ?? [:] }

    private static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }
}
