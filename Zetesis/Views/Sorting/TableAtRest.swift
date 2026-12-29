import SwiftUI

/// The long table with nothing on it to sort: a lamp, a plant, an empty tray, and on the wall over it that all is done,
/// or how far the comparing of new books has come.
struct TableAtRest: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    /// How far up the wall the words stand.
    private static let middle = 0.36

    var body: some View {
        GeometryReader { room in
            Image(nsImage: Stage.photograph(colorScheme == .dark ? "RoomRestNight" : "RoomRestDay"))
                .resizable().interpolation(.high).scaledToFill()
                .frame(width: room.size.width, height: room.size.height, alignment: .bottom)
                .clipped()
                .accessibilityHidden(true)
            words.frame(maxWidth: 460).position(x: room.size.width / 2, y: room.size.height * Self.middle)
        }
        .ignoresSafeArea(edges: .top)
    }

    @ViewBuilder
    private var words: some View {
        if let comparing = model.comparing {
            VStack(spacing: 12) {
                title("Comparing books for topics…")
                ProgressView(value: Double(comparing.done), total: Double(max(comparing.total, 1))).frame(width: 220)
                say(Text("Book \(min(comparing.done + 1, comparing.total)) of \(comparing.total)")).monospacedDigit()
            }
        } else if model.desk.hasLooked {
            // Not a word before it is known.
            VStack(spacing: 10) {
                title("Everything Is in Its Place")
                say(Text("Suggestions appear here as books are added and compared."))
            }
        }
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 30, weight: .medium, design: .serif)).foregroundStyle(ShelfLook(colorScheme).ink)
            .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
    }

    private func say(_ text: Text) -> some View {
        text.font(.system(size: 15)).foregroundStyle(ShelfLook(colorScheme).ink.opacity(0.72)).multilineTextAlignment(.center)
    }
}
