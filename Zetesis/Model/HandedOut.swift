import AppKit

/// What other programs take from Zetesis, by the clipboard or by dragging.
enum HandedOut {
    /// An address as a link, and as text for programs that take no links.
    static func write(_ address: URL, to board: NSPasteboard) {
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString(address.absoluteString, forType: .URL)
        item.setString(address.absoluteString, forType: .string)
        board.writeObjects([item])
    }

    /// A copy of a book's file. The file of the library itself stays where it is.
    static func file(_ url: URL) -> NSItemProvider? {
        let provider = NSItemProvider(contentsOf: url)
        // Without it the copy is called after its kind.
        provider?.suggestedName = url.deletingPathExtension().lastPathComponent
        return provider
    }
}
