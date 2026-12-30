import AppKit

/// Words chosen in any program, looked for in the library: Services, Search in Zetesis (Info.plist).
final class ServicesDesk: NSObject {
    @MainActor @objc func searchLibrary(_ board: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let address = board.string(forType: .string).flatMap(Sibling.search) else { return }
        OwnAddress.open(address)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let services = ServicesDesk()

    private static let patience = Duration.seconds(3)

    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.servicesProvider = services }

    /// A book just made private leaves Spotlight before the app does.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let hiding = LibraryModel.current?.spotlight.hiding else { return .terminateNow }
        Task {
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await hiding.value }
                group.addTask { try? await Task.sleep(for: Self.patience) }
                await group.next()
                sender.reply(toApplicationShouldTerminate: true)
                group.cancelAll()
            }
        }
        return .terminateLater
    }
}
