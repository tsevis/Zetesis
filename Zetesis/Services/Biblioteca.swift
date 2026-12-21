import AppKit

/// biblioteca, the companion app that turns books of other formats into PDF.
@MainActor
enum Biblioteca {
    private static let bundleID = "com.tsevis.biblioteca"
    private static let page = URL(string: "https://github.com/tsevis/biblioteca")

    private static var app: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }
    static var isInstalled: Bool { app != nil }

    /// Opens biblioteca with the books in its list, or its page on GitHub when it is not on this Mac.
    static func convert(_ books: [URL]) {
        guard let app else {
            if let page { NSWorkspace.shared.open(page) }
            return
        }
        NSWorkspace.shared.open(books, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
