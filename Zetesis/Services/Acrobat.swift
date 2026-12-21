import AppKit

/// Adobe Acrobat, or the free Reader, where one is installed.
@MainActor
enum Acrobat {
    private static let bundleIDs = ["com.adobe.Acrobat.Pro", "com.adobe.Reader"]
    private static var app: URL? {
        bundleIDs.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    /// The book's PDF, when Acrobat is there to open it.
    static func pdf(of book: Book, in library: URL?) -> URL? {
        guard let pdf = book.mainPDF, let library, app != nil else { return nil }
        return LibraryLocation.url(pdf, in: library)
    }

    static func open(_ pdf: URL) {
        guard let app else { return }
        NSWorkspace.shared.open([pdf], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
