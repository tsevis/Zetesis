import Foundation
import Observation
import OSLog

/// The shop's service: at a ring of the bell the blind comes down, the assistant brings the next books behind it,
/// greets, and raises it again as she leaves.
@MainActor @Observable
final class ShopService {
    /// When the bell was rung; nil while the window is open.
    private(set) var began: Date?
    /// How many times the bell rang.
    private(set) var rings = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    var isBusy: Bool { began != nil }

    /// Rings; the books are changed while nobody sees them. When it `isStill`, only the books change.
    func ring(isStill: Bool, change: @escaping () -> Void) {
        guard !isBusy else { return }
        rings += 1
        guard !isStill, let play = ClerkPlay.recorded else { return change() }
        began = .now
        work = Task {
            do {
                try await Task.sleep(for: .seconds(play.down))
                change()
                try await Task.sleep(for: .seconds(play.length - play.down))
            } catch { return }
            began = nil
        }
    }

    /// The room is left: the window opens at once.
    func stop() {
        work?.cancel()
        (work, began) = (nil, nil)
    }
}

extension ClerkPlay {
    /// The one that comes with the app.
    static let recorded: ClerkPlay? = {
        let play = Bundle.main.url(forResource: "WindowClerk", withExtension: "shadow").flatMap { try? Data(contentsOf: $0) }.flatMap(ClerkPlay.init)
        // Without it the books still change, only with nothing to see.
        if play == nil { Logger(subsystem: "com.tsevis.zetesis", category: "window").error("WindowClerk.shadow is missing or damaged") }
        return play
    }()
}
