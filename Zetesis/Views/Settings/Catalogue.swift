import SwiftUI

/// The card catalogue: an oak cabinet with a drawer for every page of Settings, the chosen one pulled out.
/// Its measures, in metres, are those of Scripts/art/spaces/passages.py.
struct Catalogue: View {
    @Environment(\.colorScheme) private var colorScheme
    let page: SettingsPage
    /// Points to a metre.
    let scale: Double
    let open: (SettingsPage) -> Void

    static let size = CGSize(width: 1.0, height: 1.2)
    private static let drawer = CGSize(width: 0.36, height: 0.27), card = CGSize(width: 0.262, height: 0.084)
    /// The picture of a drawer that is out, with its shade round it.
    private static let pulled = CGSize(width: 0.5, height: 0.42)
    /// The top of the upper drawers under the picture's edge, and a card's middle over its drawer's.
    private static let top = 0.18, cardUp = 0.035
    private static let across = 2

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoomPiece(name: "Catalogue").frame(width: Self.size.width * scale, height: Self.size.height * scale)
            ForEach(Array(SettingsPage.allCases.enumerated()), id: \.element) { n, item in
                DrawerOfCards(page: item, isOut: item == page, card: scaled(Self.card), pulled: scaled(Self.pulled), up: Self.cardUp * scale) { open(item) }
                    .frame(width: Self.drawer.width * scale, height: Self.drawer.height * scale)
                    .position(middle(of: n))
                    .zIndex(item == page ? 1 : 0)
            }
        }
        .frame(width: Self.size.width * scale, height: Self.size.height * scale)
    }

    private func scaled(_ size: CGSize) -> CGSize { CGSize(width: size.width * scale, height: size.height * scale) }

    private func middle(of n: Int) -> CGPoint {
        let left = (Self.size.width - Double(Self.across) * Self.drawer.width) / 2
        return CGPoint(x: (left + (Double(n % Self.across) + 0.5) * Self.drawer.width) * scale,
                       y: (Self.top + (Double(n / Self.across) + 0.5) * Self.drawer.height) * scale)
    }
}

private struct DrawerOfCards: View {
    let page: SettingsPage
    let isOut: Bool
    let card: CGSize, pulled: CGSize
    let up: Double
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            ZStack {
                if isOut {
                    RoomPiece(name: "CatalogueDrawer").frame(width: pulled.width, height: pulled.height)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
                label.offset(y: -up)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(Text(page.title))
        .accessibilityAddTraits(isOut ? .isSelected : [])
    }

    private var label: some View {
        HStack(spacing: 5) {
            Image(systemName: page.icon).font(.system(size: card.height * 0.34)).foregroundStyle(isOut ? Paper.thread : Paper.ink.opacity(0.6))
            Text(page.title).font(.system(size: card.height * 0.36, weight: .semibold, design: .serif)).foregroundStyle(Paper.ink)
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 5)
        .frame(width: card.width, height: card.height)
        .background(isHovered && !isOut ? Color.white.opacity(0.5) : .clear)
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

extension SettingsPage {
    var icon: String {
        switch self {
        case .library: "books.vertical.fill"
        case .look: "building.columns.fill"
        case .updates: "arrow.triangle.2.circlepath"
        case .meaning: "sparkle.magnifyingglass"
        case .language: "globe"
        case .help: "questionmark"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .library: "Library"
        case .look: "The Library Room"
        case .updates: "Updates"
        case .meaning: "Search by Meaning"
        case .language: "Language and Voices"
        case .help: "Help"
        }
    }
}
