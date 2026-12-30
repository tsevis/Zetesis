import SwiftUI

/// The lettering of the shop: Baskerville, which every Mac has, with Greek and Cyrillic of its own.
enum ShopType {
    static func face(_ size: Double, _ weight: Font.Weight = .regular) -> Font { .custom("Baskerville", fixedSize: size).weight(weight) }

    /// Capitals need air between them; small letters are drawn to stand close.
    static func tracking(of text: String, at size: Double) -> Double {
        let letters = text.filter(\.isLetter)
        return size * (!letters.isEmpty && letters.allSatisfy(\.isUppercase) ? 0.16 : 0.02)
    }
}

/// The topic over the glass, in small flat letters of metal: graphite by day, lit from inside at night.
struct ShopSign: View {
    let text: String
    let size: Double
    let isNight: Bool

    var body: some View {
        Text(verbatim: text).font(ShopType.face(size)).tracking(ShopType.tracking(of: text, at: size))
            .lineLimit(1).minimumScaleFactor(0.5)
            .foregroundStyle(isNight ? Color(hex: 0xFBFAF7) : Color(hex: 0x1D1E20))
            .shadow(color: isNight ? Color.white.opacity(0.4) : .black.opacity(0.22), radius: size * (isNight ? 0.16 : 0.02),
                    x: isNight ? 0 : size * 0.02, y: isNight ? 0 : size * 0.03)
    }
}

/// Why a book is in the window, in small letters on the front of the ledge: how many books of the library cite it, or how
/// many courses assign it. It opens the book's page, at the places where they do.
struct LedgeNote: View {
    @Environment(LibraryModel.self) private var model
    let book: WindowBook
    let size: Double
    let isNight: Bool

    /// Room around the small letters for the pointer.
    private static let margin = 0.5

    var body: some View {
        Button { model.window.tell(of: book, atCitations: book.citedBy > 0) } label: {
            Text(book.citedBy > 0 ? "\(book.citedBy) citations" : "\(book.courses) courses")
                .font(.system(size: size, weight: .medium)).monospacedDigit().lineLimit(1).fixedSize()
                .foregroundStyle(isNight ? Color(hex: 0xF7F5F0).opacity(0.92) : Color(hex: 0x1D1E20).opacity(0.88))
                .padding(size * Self.margin)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .help(book.citedBy > 0 ? "How many of your books cite it. Click to see which, and where." : "University courses that assign it: \(book.courses)")
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}
