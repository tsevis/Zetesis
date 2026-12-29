import SwiftUI

/// The front of a catalogue drawer: photographed ash with a steel frame, and the card in it.
struct FileDrawer: View {
    @Environment(\.colorScheme) private var colorScheme
    let name: String
    var count: Int?
    /// Books that wait on the topic's cart.
    var waiting = 0
    var symbol: String?
    var isChosen = false
    /// A book is held over it.
    var isTargeted = false
    @State private var isHovered = false

    /// The photograph's shape, and where its card is, as shares of it.
    static let shape = 3.0
    private static let card = CGRect(x: 0.084, y: 0.135, width: 0.832, height: 0.53)

    var body: some View {
        let isOut = isTargeted || isHovered
        Image(nsImage: Stage.photograph("DrawerFile")).resizable().interpolation(.high)
            .aspectRatio(Self.shape, contentMode: .fit)
            .colorMultiply(colorScheme == .dark ? House.dusk : .white)
            .overlay { GeometryReader { front in writing(front.size) } }
            .brightness(isHovered ? 0.025 : 0)
            .overlay { if isTargeted { RoundedRectangle(cornerRadius: 3).strokeBorder(Paper.thread, lineWidth: 2) } }
            .compositingGroup()
            .shadow(color: .black.opacity(isOut ? 0.5 : 0.2), radius: isOut ? 9 : 1, y: isOut ? 7 : 1)
            .scaleEffect(isTargeted ? 1.045 : isHovered ? 1.02 : 1)
            .zIndex(isOut ? 1 : 0)
            .animation(.snappy(duration: 0.18), value: isOut)
            .onHover { isHovered = $0 }
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [name, count.map { $0.formatted() }].compactMap(\.self).joined(separator: ", ")))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func writing(_ size: CGSize) -> some View {
        let card = CGRect(x: Self.card.minX * size.width, y: Self.card.minY * size.height,
                          width: Self.card.width * size.width, height: Self.card.height * size.height)
        return HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol).foregroundStyle(Paper.thread) }
            Text(name).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                .fontWeight(isChosen ? .semibold : .medium).foregroundStyle(Paper.ink.opacity(0.86))
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                if let count { Text(count, format: .number).monospacedDigit().foregroundStyle(Paper.ink.opacity(count == 0 ? 0.3 : 0.55)) }
                if waiting > 0 { CartMark(count: waiting) }
            }
        }
        .font(.system(size: 13))
        .padding(.leading, 13)
        .padding(.trailing, 10)
        .frame(width: card.width, height: card.height)
        // At night the wood goes dim, and the card stays light enough to read.
        .background(.white.opacity(colorScheme == .dark ? 0.3 : 0))
        // The card on show has a coloured edge, as the guide cards of a catalogue have.
        .overlay(alignment: .leading) { if isChosen { Paper.thread.frame(width: 4) } }
        .offset(x: card.minX, y: card.minY)
    }
}
