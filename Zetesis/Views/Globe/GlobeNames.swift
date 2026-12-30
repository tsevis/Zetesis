import SwiftUI

/// The countries' names over their books, each on a card with how many there are.
struct GlobeNames: View {
    struct Name: Identifiable, Equatable {
        let id: String
        let text: String
        let count: Int
        let at: CGPoint
        let isChosen: Bool

        /// About how much room it takes.
        var room: CGRect {
            let width = Double(text.count + count.formatted().count) * 7 + 28
            return CGRect(x: at.x - width / 2, y: at.y - 13, width: width, height: 26)
        }
    }

    let names: [Name]
    let onChoose: (String) -> Void

    var body: some View {
        ForEach(names) { name in
            Button { onChoose(name.id) } label: {
                HStack(spacing: 6) {
                    Text(name.text).font(.system(size: 12, weight: name.isChosen ? .semibold : .medium, design: .serif))
                    Text(name.count.formatted()).font(.system(size: 10)).monospacedDigit().opacity(0.55)
                }
                .foregroundStyle(Paper.ink)
                .padding(.horizontal, 8)
                .frame(height: 21)
                .background {
                    RoundedRectangle(cornerRadius: 2.5).fill(LinearGradient(colors: Paper.sheet, startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.32), radius: 2.5, y: 1.5)
                }
                // The chosen one has a coloured edge, as the shelf on show has.
                .overlay(alignment: .bottom) { if name.isChosen { House.accent.frame(height: 2.5) } }
                .fixedSize()
            }
            .buttonStyle(.plain)
            .position(name.at)
        }
    }
}

/// The book under the pointer.
struct GlobeCard: View {
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(book.title).font(.callout.weight(.semibold)).lineLimit(2)
            if !book.author.isEmpty { Text(book.author).font(.caption).lineLimit(1) }
            Text(Topic.displayName(book.topic)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(12)
        .frame(width: 260, alignment: .leading)
        .floating(in: RoundedRectangle(cornerRadius: 16))
        .allowsHitTesting(false)
    }
}
