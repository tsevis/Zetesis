import Foundation
import Observation

/// Keeps Spotlight up with the shelves, one telling at a time: what changes meanwhile is told after it.
@MainActor @Observable
final class SpotlightDesk {
    private static let key = "inSpotlight"
    /// The Mac's own search finds the books.
    var isOn = UserDefaults.standard.object(forKey: SpotlightDesk.key) as? Bool ?? true {
        didSet {
            guard isOn != oldValue else { return }
            UserDefaults.standard.set(isOn, forKey: Self.key)
            work()
        }
    }
    @ObservationIgnored private let index = SpotlightIndex()
    @ObservationIgnored private var latest: SpotlightIndex.Wanted?
    @ObservationIgnored private var isStale = false
    @ObservationIgnored private var working: Task<Void, Never>?

    /// Private books are being taken out: the app does not quit before that.
    @ObservationIgnored private(set) var hiding: Task<Void, Never>?
    @ObservationIgnored private var hidden: Set<String> = []

    func show(_ wanted: SpotlightIndex.Wanted) {
        latest = wanted
        let keys = Set(wanted.books.filter { wanted.hidden.contains($0.id) }.map(\.key))
        if keys != hidden {
            hidden = keys
            hiding = Task(priority: .userInitiated) { [index, hiding] in
                await hiding?.value
                await index.hide(keys)
            }
        }
        work()
    }

    /// It is not known which books are private: none may be there.
    func forgetAll() {
        latest = nil
        work()
    }

    private func work() {
        isStale = true
        guard working == nil else { return }
        working = Task(priority: .utility) {
            while isStale {
                isStale = false
                if isOn, let latest { await index.tell(latest) } else { await index.forget() }
            }
            working = nil
        }
    }
}
