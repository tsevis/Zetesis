import AppKit

/// AnaZetesis, the sibling that reads the books and answers.
@MainActor
enum AnaZetesis {
    private static let page = URL(string: "https://github.com/tsevis/AnaZetesis")
    /// Of the same family as this copy: a test copy speaks only to a test copy.
    private static let bundleID = (Bundle.main.bundleIdentifier ?? "com.tsevis.zetesis").replacingOccurrences(of: "zetesis", with: "anazetesis")

    static var app: URL? { Sibling.installed(among: NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)) }

    /// Whether the copy on this Mac can be asked about some books alone: an earlier one would only come forward.
    static let takesBooks: Bool = app.flatMap { Bundle(url: $0) }?.object(forInfoDictionaryKey: "AnaZetesisTakesBooks") as? Bool ?? false

    /// Its own icon, small enough for a button.
    static let icon: NSImage? = app.map { app in
        let icon = NSWorkspace.shared.icon(forFile: app.path)
        icon.size = NSSize(width: 20, height: 20)
        return icon
    }

    /// Opens it at an address, or as it was left; its page on GitHub when it is not on this Mac.
    static func open(_ address: URL? = nil) {
        guard let app else {
            if let page { NSWorkspace.shared.open(page) }
            return
        }
        let how = NSWorkspace.OpenConfiguration()
        if let address {
            NSWorkspace.shared.open([address], withApplicationAt: app, configuration: how)
        } else {
            NSWorkspace.shared.openApplication(at: app, configuration: how)
        }
    }
}
