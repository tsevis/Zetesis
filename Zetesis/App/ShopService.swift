import Foundation
import Observation

/// The shop's service: at a ring of the bell the blind comes down, the assistant brings the next books behind it, and
/// it goes up again.
@MainActor @Observable
final class ShopService {
    /// A step of the work, and how long it takes.
    enum Step: CaseIterable {
        case down, coming, laying, leaving, up

        var time: Double {
            switch self {
            case .down: 0.55
            case .coming: 1.0
            case .laying: 0.45
            case .leaving: 0.9
            case .up: 0.7
            }
        }
    }

    /// What is under way; nil while the window is open.
    private(set) var step: Step?
    /// How many times the bell rang.
    private(set) var rings = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    var isBusy: Bool { step != nil }

    /// Rings; the books are changed while nobody sees them. When it `isStill`, only the books change.
    func ring(isStill: Bool, change: @escaping () -> Void) {
        guard !isBusy else { return }
        rings += 1
        guard !isStill else { return change() }
        step = .down
        work = Task {
            for next in Step.allCases {
                step = next
                if next == .coming { change() }
                do { try await Task.sleep(for: .seconds(next.time)) } catch { break }
            }
            step = nil
        }
    }

    /// The room is left: the window opens at once.
    func stop() {
        work?.cancel()
        (work, step) = (nil, nil)
    }
}
