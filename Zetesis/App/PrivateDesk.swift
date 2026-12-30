import AppKit
import LocalAuthentication
import Observation

/// The private collection: what is in it, its password, and whether it is open now. It is locked at every launch.
@MainActor @Observable
final class PrivateDesk {
    /// What the person is asked for.
    enum Request: Identifiable {
        /// A first password; the books go in once there is one.
        case make([Book])
        case open
        case change
        /// A new password in place of a forgotten one, after macOS has asked who it is.
        case replace

        var id: Int {
            switch self {
            case .make: 0
            case .open: 1
            case .change: 2
            case .replace: 3
            }
        }
    }

    private(set) var vault = PrivateStore.load() { didSet { PrivateStore.save(vault) } }
    private(set) var isOpen = false
    /// Counts the times it was locked: the rooms are drawn anew, with nothing of it left on screen.
    private(set) var lockings = 0
    var request: Request?
    /// What whoever guesses waits after each wrong password.
    private static let penalty = Duration.seconds(1)
    @ObservationIgnored private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    var hasPassword: Bool { vault.password != nil }
    var collection: PrivateCollection { vault.collection }

    func keep(_ collection: PrivateCollection) { vault = PrivateVault(password: vault.password, collection: collection) }
    func open() { isOpen = true }

    /// What is kept now, locked: a safety copy may have brought back a collection that was lost.
    func reload() {
        lock()
        vault = PrivateStore.load()
    }

    func lock() {
        isOpen = false
        lockings += 1
    }

    func isRight(_ typed: String) async -> Bool {
        guard let password = vault.password else { return false }
        if await Task.detached(priority: .userInitiated, operation: { password.matches(typed) }).value { return true }
        try? await Task.sleep(for: Self.penalty)
        return false
    }

    func setPassword(_ typed: String) async -> Bool {
        guard let made = await Task.detached(priority: .userInitiated, operation: { PrivatePassword.make(typed) }).value else { return false }
        vault = PrivateVault(password: made, collection: vault.collection)
        return true
    }

    /// Touch ID or the password of the Mac.
    func isOwner() async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "set a new password for your private collection"))) ?? false
    }

    /// Calls `action` when the person leaves the Mac: the screen sleeps or is locked, or another user takes it.
    func whenLeft(_ action: @escaping @MainActor () -> Void) {
        let workspace = NSWorkspace.shared.notificationCenter
        let signs: [(NotificationCenter, Notification.Name)] = [
            (workspace, NSWorkspace.screensDidSleepNotification), (workspace, NSWorkspace.willSleepNotification),
            (workspace, NSWorkspace.sessionDidResignActiveNotification),
            (DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")),
        ]
        observers = signs.map { center, name in
            (center, center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { action() } })
        }
    }
}
