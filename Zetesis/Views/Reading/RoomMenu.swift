import SwiftUI

/// What the reader has chosen for the room; kept between books and launches.
enum RoomChoice {
    static let layout = "roomLayout"
    static let scene = "roomScene"
    static let margin = "roomMargin"
    static let margins: ClosedRange<Double> = 10...140
    static let usualMargin = 44.0
}

/// The card that answers a click on the room's margin: how the pages lie, what stands round them,
/// how wide the margin is, and what else can be done with the book.
struct RoomMenu: View {
    static let width: CGFloat = 316
    @Binding var layout: PageLayout
    @Binding var scene: RoomScene
    @Binding var margin: Double
    @Binding var picturePath: String
    let picture: CGImage?
    /// Nil when the book has no pages found to list.
    let hits: Binding<Bool>?
    let acrobat: (() -> Void)?
    let finder: (() -> Void)?
    let link: (() -> Void)?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Pages")
            Picker("Pages", selection: $layout) {
                Label("One Page", systemImage: "doc").tag(PageLayout.one)
                Label("Two Pages", systemImage: "book").tag(PageLayout.two)
                Label("Scroll", systemImage: "scroll").tag(PageLayout.scroll)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            title("Round the Book")
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(RoomScene.allCases) { place in
                    Button { choose(place) } label: { swatch(place) }.buttonStyle(.plain)
                }
            }
            if scene == .picture {
                Button("Choose Another Picture…") { askForPicture() }.controlSize(.small)
            }
            title("Margin")
            Slider(value: $margin, in: RoomChoice.margins) {
                Text("Margin")
            } minimumValueLabel: {
                Image(systemName: "rectangle.portrait").font(.title3)
            } maximumValueLabel: {
                Image(systemName: "rectangle.portrait.inset.filled").font(.title3)
            }
            .labelsHidden()
            Divider()
            actions
        }
        .padding(14)
        .frame(width: Self.width)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private func swatch(_ place: RoomScene) -> some View {
        VStack(spacing: 3) {
            ZStack {
                RoomBackdrop(scene: place, picture: picture)
                if place == .picture, picture == nil {
                    Image(systemName: "photo.badge.plus").foregroundStyle(.secondary)
                }
            }
            .frame(height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(place == scene ? House.accent : .primary.opacity(0.15), lineWidth: place == scene ? 2.5 : 1))
            Text(place.name).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
        }
        .contentShape(Rectangle())
        .accessibilityLabel(place.name)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") {
                NSApp.keyWindow?.toggleFullScreen(nil)
            }
            if let hits {
                Toggle("Pages Found", systemImage: "list.bullet.rectangle", isOn: hits).toggleStyle(.button)
            }
            Spacer(minLength: 0)
            if let link {
                Button("Copy Link to This Page", systemImage: "link", action: link).help("Copy Link to This Page")
                    .labelStyle(.iconOnly)
            }
            if let acrobat {
                Button("Open in Acrobat", systemImage: "arrow.up.forward.app", action: acrobat).help("Open in Acrobat")
                    .labelStyle(.iconOnly)
            }
            if let finder {
                Button("Show in Finder", systemImage: "folder", action: finder).help("Show in Finder")
                    .labelStyle(.iconOnly)
            }
        }
        .controlSize(.small)
    }

    private func choose(_ place: RoomScene) {
        if place == .picture, picture == nil, !askForPicture() { return }
        scene = place
    }

    @discardableResult private func askForPicture() -> Bool {
        guard let path = RoomPicture.choose() else { return false }
        picturePath = path
        return true
    }
}

/// The book's name and where the reader is in it, with a step back and a step forward.
/// A click on the place turns it into a field: a page typed there, and Return, goes to it.
struct RoomFoot<Tools: View>: View {
    private static var fieldSize: CGSize { CGSize(width: 52, height: 15) }
    let title: String
    let place: String
    /// Nil where the pages scroll: there is no step to take.
    let step: ((Int) -> Void)?
    /// Goes to the page that was typed and says whether there was one; nil where the book has no pages to go to.
    var go: ((String) -> Bool)?
    /// Typing is over, with or without a page: the keys are the pages' again.
    var done: () -> Void = {}
    /// What else the book offers, at the slip's end.
    @ViewBuilder let tools: Tools
    /// A page is being typed where the slip says where the reader is.
    @State private var isAsking = false

    var body: some View {
        HStack(spacing: 10) {
            if let step { arrow("chevron.left", "Previous Page") { step(-1) } }
            Text(title).fontWeight(.medium).lineLimit(1).truncationMode(.middle).frame(maxWidth: 380)
            if let go, isAsking {
                PageField(go: go, end: end)
                    .frame(width: Self.fieldSize.width, height: Self.fieldSize.height)
                    .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            } else if go != nil {
                Button { isAsking = true } label: { Text(place).monospacedDigit().foregroundStyle(.secondary).lineLimit(1) }
                    .buttonStyle(.plain)
                    .contentShape(Rectangle())
                    .keyboardShortcut("g", modifiers: [.command, .option])
                    .help("Go to Page…")
                    .accessibilityLabel("Go to Page…")
                    .accessibilityValue(place)
            } else {
                Text(place).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
            if let step { arrow("chevron.right", "Next Page") { step(1) } }
            tools
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.1)))
        .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
    }

    private func end() {
        guard isAsking else { return }
        isAsking = false
        done()
    }

    private func arrow(_ symbol: String, _ name: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).fontWeight(.semibold).frame(width: 18, height: 16) }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .help(name)
            .accessibilityLabel(name)
    }
}
