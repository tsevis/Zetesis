import Foundation

/// What the person decided in the Study, kept per library.
enum StudyStore {
    static func load(for library: URL) -> StudyRecord { DecisionStore.standard.loadJSON(.study, for: library) ?? StudyRecord() }

    static func save(_ record: StudyRecord, for library: URL) { DecisionStore.standard.keepJSON(record, as: .study, for: library) }
}
