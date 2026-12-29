import AppKit

/// The app's artwork and identity: the TVD mark, the splash key art and the version.
enum Brand {
    static let name = "Zetesis"
    static let website = URL(string: "https://tsevis.com")
    static let github = URL(string: "https://github.com/tsevis")

    static var tagline: String { String(localized: "Searches inside every book of a library.") }

    /// Loaded by URL so a missing file shows up as an empty image here, not as a
    /// silently blank asset lookup somewhere in a view.
    static let logo = resource("TVDLogo", "pdf")
    static let splashArt = resource("SplashArt", "jpg")
    /// Old books on shelves, for the guide.
    static let guideArt = resource("GuideArt", "jpg")
    static let guideOrnament = resource("GuideOrnament", "jpg")
    static let guideNeedlework = resource("GuideNeedlework", "jpg")
    static let guideLettering = resource("GuideLettering", "jpg")

    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return String(localized: "Version \(short) (\(build))")
    }

    static func resource(_ name: String, _ ext: String) -> NSImage {
        file(name, ext).flatMap(NSImage.init(contentsOf:)) ?? NSImage()
    }

    static func file(_ name: String, _ ext: String) -> URL? { Bundle.main.url(forResource: name, withExtension: ext) }
}
