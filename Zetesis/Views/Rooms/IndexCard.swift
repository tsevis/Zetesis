import SwiftUI

/// A card of the catalogue: a title, who wrote it, and a number or a word in its corner.
struct IndexCard: View {
    let title: String
    let byline: String
    let mark: String
    /// It can be had for free.
    var isFree = false
    var isChosen = false
    @State private var isHovered = false

    static let gap = 16.0
    static let columns = [GridItem(.adaptive(minimum: 216, maximum: 300), spacing: gap, alignment: .top)]
    static let height = 128.0
    private static let free = Color(.sRGB, red: 0.18, green: 0.49, blue: 0.33)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if isFree {
                    Text("Free").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(Self.free, in: Capsule())
                }
                Spacer()
                Text(verbatim: mark).font(.system(size: 12, weight: .semibold)).foregroundStyle(Paper.thread).monospacedDigit()
            }
            .frame(height: 26)
            // The red line under the heading of a ruled card.
            .overlay(alignment: .bottom) { Paper.thread.opacity(0.4).frame(height: 0.7).padding(.horizontal, -14) }
            Text(title).font(.system(size: 15, weight: .semibold, design: .serif)).lineLimit(3).minimumScaleFactor(0.85)
                .foregroundStyle(Paper.ink).padding(.top, 10)
            Spacer(minLength: 4)
            Text(byline).font(.system(size: 11.5)).foregroundStyle(Paper.ink.opacity(0.6)).lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .background(LinearGradient(colors: Paper.sheet, startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(isChosen ? Paper.thread : .black.opacity(0.08), lineWidth: isChosen ? 2 : 0.5) }
        .compositingGroup()
        .shadow(color: .black.opacity(isHovered ? 0.3 : 0.18), radius: isHovered ? 9 : 3, y: isHovered ? 6 : 2)
        .offset(y: isHovered ? -2 : 0)
        .animation(.snappy(duration: 0.18), value: isHovered)
        .onHover { isHovered = $0 }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [title, byline, mark, isFree ? String(localized: "Free") : ""].filter { !$0.isEmpty }.joined(separator: ", ")))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
