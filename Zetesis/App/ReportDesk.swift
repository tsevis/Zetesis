import Foundation
import Observation
import os

/// My Library: the engine's report, what is shown of it, and what is chosen in it.
@MainActor @Observable
final class ReportDesk {
    enum Tab: Hashable { case missing, duplicates }

    private(set) var report = LibraryReport.empty
    /// The engine has written a report for this library.
    private(set) var isReady = false
    var hidden: Set<String> = []
    var tab: Tab = .missing
    var chosenMissing: LibraryReport.MissingBook.ID?
    var chosenDuplicates: LibraryReport.DuplicateGroup?
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "report")

    func clear() {
        (report, isReady, hidden, chosenMissing, chosenDuplicates) = (.empty, false, [], nil, nil)
    }

    /// Reads the report the engine left beside the index, off the main thread.
    func load(library: URL) async {
        hidden = HiddenFindings.load(for: library)
        guard let url = LibraryLocation.report(for: library) else { return }
        do {
            let read = try await Task.detached(priority: .utility) {
                try JSONDecoder().decode(LibraryReport.self, from: Data(contentsOf: url))
            }.value
            (report, isReady) = (read, true)
        } catch {
            Self.log.error("the report could not be read: \(error.localizedDescription, privacy: .public)")
        }
    }
}

extension LibraryModel {
    /// The report without what was hidden.
    var shownReport: LibraryReport { reportDesk.report.visible(books: booksByID, hidden: reportDesk.hidden) }

    /// Hides a finding, or shows every hidden one again; ⌘Z takes it back.
    func hideFinding(_ id: String) { setHidden(reportDesk.hidden.union([id])) }
    func showHiddenFindings() { setHidden([]) }

    private func setHidden(_ findings: Set<String>) {
        guard let library else { return }
        let before = reportDesk.hidden
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                if model.library == library { model.setHidden(before) }
            }
        }
        undoManager?.setActionName(String(localized: "Hide"))
        reportDesk.hidden = findings
        HiddenFindings.save(findings, for: library)
    }
}
