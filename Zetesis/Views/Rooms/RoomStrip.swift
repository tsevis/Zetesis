import SwiftUI

/// One of the places of a room.
struct RoomPlace<Tag: Hashable>: Identifiable {
    let id: Tag
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey, _ id: Tag) { (self.id, self.title) = (id, title) }
}

/// At the top of a room that has more than one place: where one stands, and what can be done there. It floats over
/// the room, in the manner of the bar of the rooms.
struct RoomStrip<Tag: Hashable, Tools: View>: View {
    let places: [RoomPlace<Tag>]
    @Binding var place: Tag
    @ViewBuilder let tools: Tools
    @Namespace private var mark

    static var height: Double { 52 }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) { ForEach(places) { button($0) } }
                .padding(3)
                .floating()
                .animation(.smooth(duration: 0.28), value: place)
            Spacer(minLength: 12)
            tools
        }
        .padding(.horizontal, 14)
        .frame(height: Self.height)
    }

    private func button(_ one: RoomPlace<Tag>) -> some View {
        let isHere = one.id == place
        return Button { place = one.id } label: {
            StripLabel(text: Text(one.title), isHere: isHere, mark: mark)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isHere ? .isSelected : [])
    }
}

/// A word of a strip, on paper of its own when one stands there.
struct StripLabel: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: Text
    let isHere: Bool
    /// It opens a menu.
    var opens = false
    /// The strip the paper slides along.
    var mark: Namespace.ID?

    var body: some View {
        HStack(spacing: 5) {
            text
            if opens { Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).accessibilityHidden(true) }
        }
        .font(.system(size: 13, weight: isHere ? .semibold : .regular)).monospacedDigit().lineLimit(1).fixedSize()
        .foregroundStyle(isHere ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.78)))
        .padding(.horizontal, 13)
        .frame(height: 26)
        .background {
            if isHere, let mark { paper.matchedGeometryEffect(id: "here", in: mark) } else if isHere { paper }
        }
        .contentShape(Capsule())
    }

    /// Paper under the colour: the room behind the glass may be dark green leather.
    private var paper: some View {
        Capsule().fill(colorScheme == .dark ? Color(white: 0.09, opacity: 0.8) : Color(white: 1, opacity: 0.88))
            .overlay { Capsule().fill(Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.13)) }
    }
}
