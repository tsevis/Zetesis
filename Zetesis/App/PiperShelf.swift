import Foundation
import Observation

/// Piper's voices as Settings shows them: which are on the Mac, which are on their way and which did not come.
@MainActor @Observable
final class PiperShelf {
    /// False in a build made without Piper, and on a Mac that cannot run it.
    let isOffered = PiperEngine.program != nil
    private(set) var here: [PiperVoice]
    /// How much of each has come, from 0 to 1.
    private(set) var coming: [String: Double] = [:]
    private(set) var troubles: [String: String] = [:]
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let store: PiperStore

    init() {
        let store = PiperStore(folder: LibraryLocation.supportFolder.appending(path: "Voices", directoryHint: .isDirectory))
        self.store = store
        store.sweep()
        here = PiperEngine.program == nil ? [] : PiperVoice.all.filter(store.has)
    }

    func voices(for code: String) -> [PiperVoice] { isOffered ? PiperVoice.all(for: code) : [] }

    func model(of id: String) -> URL? { here.first { $0.id == id }.map(store.model) }

    /// - Parameter then: told when it is here.
    func fetch(_ voice: PiperVoice, then: @escaping @MainActor () -> Void) {
        guard tasks[voice.id] == nil else { return }
        (coming[voice.id], troubles[voice.id]) = (0, nil)
        tasks[voice.id] = Task {
            do {
                try await store.fetch(voice) { part in Task { @MainActor in self.progress(part, of: voice.id) } }
                here = PiperVoice.all.filter { $0 == voice || here.contains($0) }
                then()
            } catch {
                if !Task.isCancelled { troubles[voice.id] = error.localizedDescription }
            }
            (tasks[voice.id], coming[voice.id]) = (nil, nil)
        }
    }

    func stop(_ voice: PiperVoice) { tasks[voice.id]?.cancel() }

    func remove(_ voice: PiperVoice) {
        do {
            try store.remove(voice)
            here = here.filter { $0 != voice }
        } catch {
            troubles[voice.id] = error.localizedDescription
        }
    }

    /// One word for each hundredth, and none after it is here.
    private func progress(_ part: Double, of id: String) {
        if let last = coming[id], part - last >= 0.01 { coming[id] = part }
    }
}
