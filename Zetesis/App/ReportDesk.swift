import Foundation
import Observation
import os

/// My Library: the engine's report, what is shown of it, and what is chosen in it.
@MainActor @Observable
final class ReportDesk {
    enum Tab: Hashable { case missing, duplicates, convert }

    private(set) var report = LibraryReport.empty { didSet { revision += 1 } }
    /// The engine has written a report for this library.
    private(set) var isReady = false
    /// Books of the library's folders in formats that must become PDF first.
    private(set) var toConvert = FolderSurvey()
    var hidden: Set<String> = [] { didSet { revision += 1 } }
    /// Counts the changes of what is shown of the report.
    private(set) var revision = 0
    @ObservationIgnored private var twinsMade: (books: Int, findings: Int, twins: Twins)?
    var tab: Tab = .missing
    var chosenMissing: LibraryReport.MissingBook.ID?
    var chosenDuplicates: LibraryReport.DuplicateGroup?
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "report")

    func clear() {
        (report, isReady, hidden, chosenMissing, chosenDuplicates) = (.empty, false, [], nil, nil)
        (toConvert, tab) = (FolderSurvey(), .missing)
    }

    /// The groups of copies that are shown, worked out once for each state of the books and the report:
    /// every shelf asks for them each time it is drawn.
    func twins(books: [Int64: Book], revision booksRevision: Int) -> Twins {
        if let twinsMade, twinsMade.books == booksRevision, twinsMade.findings == revision { return twinsMade.twins }
        let made = Twins(groups: report.visible(books: books, hidden: hidden).duplicates)
        twinsMade = (booksRevision, revision, made)
        return made
    }

    /// Looks for books of other formats; the engine does not list them.
    func findOtherFormats(library: URL) async {
        var found = FolderSurvey()
        for folder in [library] + LibraryFolders.urls(for: library) { found = found + (await GuideDesk.survey(folder)) }
        guard !Task.isCancelled else { return }
        toConvert = found
        if found.convertible.isEmpty && tab == .convert { tab = .missing }
    }

    /// The library whose report was asked for last.
    @ObservationIgnored private var asked: URL?

    /// Reads the report the engine left beside the index, off the main thread.
    func load(library: URL) async {
        hidden = HiddenFindings.load(for: library)
        asked = library
        guard let url = LibraryLocation.report(for: library) else { return }
        do {
            let read = try await Task.detached(priority: .utility) {
                try JSONDecoder().decode(LibraryReport.self, from: Data(contentsOf: url))
            }.value
            guard asked == library else { return }  // another library was opened meanwhile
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
