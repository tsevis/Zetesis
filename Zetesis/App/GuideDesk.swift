import Foundation
import Observation

/// The guide that makes a library in a few steps, and what was chosen in it so far.
@MainActor @Observable
final class GuideDesk {
    enum Step: Int, CaseIterable { case welcome, folders, found, topics, privacy, features }

    var isShown = false
    var step: Step = .welcome
    /// The first is the library itself; the others are added to it.
    private(set) var folders: [URL] = []
    /// What each folder holds, once it has been counted.
    private(set) var surveys: [URL: FolderSurvey] = [:]
    /// Why the last folder was not taken.
    private(set) var refusal: String?
    @ObservationIgnored private var counting: [URL: Task<Void, Never>] = [:]

    var total: FolderSurvey { folders.compactMap { surveys[$0] }.reduce(FolderSurvey(), +) }
    var isCounting: Bool { folders.contains { surveys[$0] == nil } }

    /// Opens the guide at its beginning, or at a page of it, with the folders of the library in use.
    func begin(library: URL?, at first: Step = .welcome) {
        counting.values.forEach { $0.cancel() }
        (counting, surveys, refusal, step) = ([:], [:], nil, first)
        folders = library.map { [$0] + LibraryFolders.urls(for: $0) } ?? []
        folders.forEach(count)
        isShown = true
    }

    func add(_ urls: [URL]) {
        refusal = nil
        for url in urls {
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue else {
                refusal = String(localized: "“\(url.lastPathComponent)” is not a folder.")
                continue
            }
            if let other = FolderNames.overlapping(url, with: folders) {
                refusal = String(localized: "“\(url.lastPathComponent)” is already covered: it and “\(other.lastPathComponent)” share books.")
                continue
            }
            folders.append(url)
            count(url)
        }
    }

    func remove(_ folder: URL) {
        counting.removeValue(forKey: folder)?.cancel()
        folders.removeAll { $0 == folder }
        surveys[folder] = nil
        refusal = nil
    }

    private func count(_ folder: URL) {
        counting[folder] = Task {
            let survey = await Self.survey(folder)
            if !Task.isCancelled { surveys[folder] = survey }
        }
    }

    /// Counts a folder's books off the main thread: a large one on a slow disk takes a while.
    nonisolated static func survey(_ folder: URL) async -> FolderSurvey {
        let readsDjVu = EngineProgram.hasTool("djvutxt")
        let work = Task.detached(priority: .userInitiated) { FolderSurvey(of: folder, readsDjVu: readsDjVu) }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }
}

extension LibraryModel {
    /// Makes the library of the guide's folders, or changes the folders of the one in use.
    func buildFromGuide() {
        guard let first = guide.folders.first else { return }
        let isSame = first == library
        guard !isSame || LibraryFolders.areKnown(for: first) else { return errorMessage = DecisionStore.trouble }
        let before = library.map(LibraryFolders.load)
        LibraryFolders.set(Array(guide.folders.dropFirst()), for: first)
        if !isSame {
            open(first)
        } else if LibraryFolders.load(for: first) != before {
            foldersChanged()
        }
    }

    /// Adds a folder to the library in use, or says why not.
    func addFolder(_ folder: URL) -> String? {
        guard let library else { return nil }
        guard LibraryFolders.areKnown(for: library) else { return DecisionStore.trouble }
        let folders = LibraryFolders.urls(for: library)
        if let other = FolderNames.overlapping(folder, with: [library] + folders) {
            return String(localized: "“\(folder.lastPathComponent)” is already covered: it and “\(other.lastPathComponent)” share books.")
        }
        LibraryFolders.set(folders + [folder], for: library)
        foldersChanged()
        return nil
    }

    func removeFolder(_ folder: URL) {
        guard let library else { return }
        LibraryFolders.set(LibraryFolders.urls(for: library).filter { $0 != folder }, for: library)
        foldersChanged()
    }

    /// The engine and the LaunchAgent learn of the folders from their environment.
    private func foldersChanged() {
        guard let library else { return }
        updater.start(library: library)
        rewriteAgent()
    }
}
