import QuickLookThumbnailing
import SwiftUI

/// A book of the library in the finder: its cover, its title, and whose shelf it would leave.
struct FinderTile: View {
    let book: Book, isPaper: Bool, isChosen: Bool
    let toggle: () -> Void

    var body: some View {
        let names = [book.title, book.author].filter { !$0.isEmpty }
        TileFrame(title: book.title, place: Topic.displayName(book.topic), mark: isPaper ? "Paper" : nil, isChosen: isChosen,
                  help: names.joined(separator: "\n"), spoken: names.joined(separator: ", "), toggle: toggle) {
            KeptCover(book: book, size: .full)
        }
    }
}

/// A file that is not in the library yet: its first page, its name, and the folder it is in.
struct FileTile: View {
    let file: URL, isChosen: Bool
    let toggle: () -> Void

    var body: some View {
        let name = file.deletingPathExtension().lastPathComponent
        TileFrame(title: name, place: file.deletingLastPathComponent().lastPathComponent, mark: nil, isChosen: isChosen,
                  help: file.path(percentEncoded: false), spoken: name, toggle: toggle) {
            FilePicture(file: file)
        }
    }
}

/// The first page of a file, as the Finder shows it.
struct FilePicture: View {
    @Environment(\.displayScale) private var scale
    let file: URL
    @State private var picture: CGImage?

    private static let size = CGSize(width: 124, height: 124)

    var body: some View {
        Group {
            if let picture {
                Image(decorative: picture, scale: 1).resizable().aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: 3).fill(.quaternary).aspectRatio(0.7, contentMode: .fit)
                    .overlay(Image(systemName: "book.closed").foregroundStyle(.tertiary))
            }
        }
        .task(id: file) {
            let request = QLThumbnailGenerator.Request(fileAt: file, size: Self.size, scale: scale, representationTypes: .thumbnail)
            let made = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
            if !Task.isCancelled { picture = made }
        }
    }
}

/// What the tiles of the finder have in common: a click chooses, another leaves out.
private struct TileFrame<Cover: View>: View {
    let title: String, place: String, mark: LocalizedStringKey?, isChosen: Bool
    let help: String, spoken: String
    let toggle: () -> Void
    @ViewBuilder let cover: Cover
    @State private var isHovered = false

    private static var coverHeight: Double { 124 }

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 4) {
                cover.frame(maxWidth: .infinity).frame(height: Self.coverHeight, alignment: .bottom)
                    .shadow(color: .black.opacity(0.25), radius: isHovered ? 6 : 2, y: 1)
                    .overlay(alignment: .topTrailing) {
                        if isChosen {
                            Image(systemName: "checkmark.circle.fill").font(.title2).symbolRenderingMode(.palette)
                                .foregroundStyle(.white, House.accent).padding(3).transition(.scale.combined(with: .opacity))
                        }
                    }
                    .scaleEffect(isHovered ? 1.05 : 1, anchor: .bottom)
                Text(verbatim: title).font(.caption.weight(.semibold)).lineLimit(2)
                if let mark { Text(mark).font(.caption2).foregroundStyle(House.accent) }
                Text(verbatim: place).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
            .background(House.accent.opacity(isChosen ? 0.14 : 0), in: .rect(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.snappy(duration: 0.18), value: isHovered)
        .animation(.snappy(duration: 0.18), value: isChosen)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .help(Text(verbatim: help))
        .accessibilityLabel(Text(verbatim: spoken))
    }
}

/// The foot of the finder: what is chosen so far, each with a click to leave it out, and the button that puts it up.
struct FinderFoot: View {
    let desk: FinderDesk
    let close: (() -> Void)?
    let put: () -> Void

    private static let height = 58.0, cover = CGSize(width: 32, height: 42)

    var body: some View {
        HStack(spacing: 10) {
            if desk.count == 0 {
                Text("Click the books that belong here.").foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 5) {
                        ForEach(desk.books) { book in small(book.title) { desk.toggle(book) } cover: { KeptCover(book: book, size: .tile) } }
                        ForEach(desk.files, id: \.self) { file in
                            small(file.lastPathComponent) { desk.toggle(file) } cover: { FilePicture(file: file) }
                        }
                    }
                }
                .scrollIndicators(.never)
                .defaultScrollAnchor(.trailing, for: .sizeChanges)
                if !desk.files.isEmpty {
                    Text("To be copied into your library: \(desk.files.count)").font(.caption).foregroundStyle(.secondary).fixedSize()
                }
                Button("Clear") { desk.letGo() }.fixedSize()
                Button("Put \(desk.count) Books on the Shelf", action: put).buttonStyle(.borderedProminent).fixedSize()
            }
            if let close { Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction).fixedSize() }
        }
        .padding(.horizontal, 14)
        .frame(height: Self.height)
    }

    private func small(_ title: String, drop: @escaping () -> Void, @ViewBuilder cover: () -> some View) -> some View {
        Button(action: drop) { cover().frame(width: Self.cover.width, height: Self.cover.height).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .help("Leave out “\(title)”")
            .accessibilityLabel("Leave out “\(title)”")
    }
}
