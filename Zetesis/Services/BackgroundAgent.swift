import Foundation
import ServiceManagement

/// Updates by macOS while the app is closed. macOS lists them under the app's name in System Settings, General, Login
/// Items & Extensions, where the person can forbid them (EngineSwift/BackgroundUpdates.swift, LibraryWatch.swift).
enum BackgroundAgent {
    enum State { case off, on, notAllowed }

    private static let plist = "com.tsevis.zetesis.updates.plist"
    private static let oldAgents = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents")

    private static var service: SMAppService { SMAppService.agent(plistName: plist) }

    static var state: State {
        switch service.status {
        case .enabled: .on
        case .requiresApproval: .notAllowed
        default: hasOldAgent ? .on : .off
        }
    }

    /// One of a version up to 1.15.0, which made its own.
    private static var hasOldAgent: Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: oldAgents.path)) ?? []
        return names.contains { $0.hasPrefix("com.tsevis.zetesis.update.") }
    }

    static func set(_ on: Bool, library: URL) async throws {
        if on { try await switchOn(library) } else { try await switchOff(library) }
    }

    private static func switchOn(_ library: URL) async throws {
        try await ask("watch", library)
        // Asked once only: what the person forbade in System Settings stays so.
        if ![.enabled, .requiresApproval].contains(service.status) {
            do { try service.register() } catch where service.status == .requiresApproval {}
        }
        // Until macOS allows the new one, the old agents go on.
        if service.status == .enabled { try await ask("retire-agents", library) }
    }

    private static func switchOff(_ library: URL) async throws {
        if [.enabled, .requiresApproval].contains(service.status) { try await service.unregister() }
        try await ask("unwatch", library)
    }

    private static func ask(_ job: String, _ library: URL) async throws {
        try await EngineProgram.run(job, library: library) { String(localized: "Background updates were not changed (code \($0)).") }
    }

    static func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
