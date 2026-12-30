import SwiftUI

/// What the balloon says: how the copies are alike, what each file tells, and which one to keep.
struct CopyReport: View {
    @Environment(LibraryModel.self) private var model
    let group: LibraryReport.DuplicateGroup
    let done: () -> Void
    /// More copies than this are scrolled through.
    private static let shownAtOnce = 4

    var body: some View {
        let books = model.copies(of: group), choice = model.choice(among: group)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(group.kind.headline).font(.headline)
                if choice.isEquallySharp { Text("Equally sharp").font(.caption).foregroundStyle(.secondary) }
            }
            verdict(choice, books: books)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(books) { book in
                        CopyColumn(book: book, isSuggested: choice.keep == book.id && choice.reason != .unread) {
                            model.keep(book, of: group)
                            done()
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .frame(width: Double(min(books.count, Self.shownAtOnce)) * (CopyColumn.width + 8) - 8)
            HStack(alignment: .firstTextBaseline) {
                Text("The others go to the folder “_Duplicates” of your library. Delete them there, or move them elsewhere.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("Not Duplicates") {
                    model.hideFinding(LibraryReport.key(of: group, books: model.booksByID))
                    done()
                }
                .controlSize(.small)
                .help("They are not copies of one book, or you want them all")
            }
        }
        .task(id: group) { model.readCopies(of: group, first: true) }
    }

    @ViewBuilder
    private func verdict(_ choice: CopyChoice, books: [Book]) -> some View {
        if choice.reason == .unread {
            let isMissing = books.contains { model.copyDesk.unread.contains($0.key) }
            Label(isMissing ? "The files cannot be read: is the library’s disk connected?" : "Reading the files…",
                  systemImage: isMissing ? "externaldrive.badge.xmark" : "hourglass")
                .font(.callout).foregroundStyle(.secondary)
        } else {
            Label {
                Text(choice.reason.sentence).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "bookmark.fill").foregroundStyle(KeepRibbon.colour)
            }
            .font(.callout)
        }
    }
}

/// One copy in the balloon: its cover, its file, what the file tells, and the button that keeps it.
private struct CopyColumn: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book
    let isSuggested: Bool
    let keep: () -> Void
    static let width = 172.0

    var body: some View {
        let facts = model.copyDesk.facts[book.key]
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 8) {
                KeptCover(book: book, size: .tile).frame(width: 40, height: 56).shadow(radius: 1, y: 1)
                Text(name).font(.caption.weight(.semibold)).lineLimit(4).truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(height: 60, alignment: .top)
            VStack(alignment: .leading, spacing: 2) {
                if let facts {
                    Text(facts.make.label(file: book.mainFile))
                    Text("\(facts.pages) pages")
                    Text(verbatim: [facts.bytes.formatted(.byteCount(style: .file)), facts.year.map { String($0) }]
                        .compactMap { $0 }.joined(separator: " · "))
                } else {
                    Text("\(book.pages) pages")
                    Text(verbatim: "…")
                    Text(verbatim: " ")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            // One line: a topic that wraps would push this copy's buttons below its neighbours'.
            TopicChip(book: book).font(.caption2).lineLimit(1)
            HStack(spacing: 6) {
                Button("Keep", action: keep).buttonStyle(KeepButtonStyle(isSuggested: isSuggested))
                    .help("Keep this copy; the others go to the folder “_Duplicates”")
                Spacer(minLength: 0)
                Button("Read", systemImage: "book") {
                    openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
                }
                if let file {
                    Button("Show in Finder", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                }
            }
            .labelStyle(.iconOnly)
            .controlSize(.small)
            .disabled(!model.libraryIsReachable)
        }
        .padding(8)
        .frame(width: Self.width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(isSuggested ? KeepRibbon.colour.opacity(0.14) : Color.primary.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(isSuggested ? KeepRibbon.colour : .clear, lineWidth: 1.5))
    }

    private var name: String { (book.mainFile ?? book.key).split(separator: "/").last.map(String.init) ?? book.title }

    private var file: URL? {
        guard let library = model.library, let path = book.mainFile else { return nil }
        return LibraryLocation.url(path, in: library)
    }
}

/// "Keep" in the ribbon's green on the copy the balloon suggests, plain on the others.
private struct KeepButtonStyle: ButtonStyle {
    let isSuggested: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleOnly)
            .fixedSize()
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .frame(height: 20)
            .foregroundStyle(isSuggested ? Color.white : .primary)
            .background(Capsule().fill(isSuggested ? KeepRibbon.colour : Color.primary.opacity(0.12)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension LibraryReport.Kind {
    /// What the copies of a group are to one another, as a sentence.
    var headline: String {
        switch self {
        case .file: String(localized: "These are the same file.")
        case .copy: String(localized: "The same edition, in different files.")
        case .text: String(localized: "The same book, perhaps in different editions.")
        case .edition: String(localized: "Different editions of one book.")
        case .contained: String(localized: "One of these is inside the other.")
        }
    }
}

extension CopyFacts.Make {
    func label(file: String?) -> String {
        switch self {
        case .typeset: String(localized: "Typeset, not scanned")
        case .scan(let dpi, true): String(localized: "Colour scan · \(dpi) dpi")
        case .scan(let dpi, false): String(localized: "Grey scan · \(dpi) dpi")
        case .unknown: file.map { ($0 as NSString).pathExtension.uppercased() } ?? ""
        }
    }
}

extension CopyChoice.Reason {
    /// Why the marked copy is the one to keep.
    var sentence: String {
        switch self {
        case .identical: String(localized: "Keep either: there is nothing to choose between them.")
        case .filedByHand: String(localized: "Keep the marked one: it is the one you filed yourself.")
        case .typeset: String(localized: "Keep the marked one: its pages are set from text, sharp at any size.")
        case .sharper(let dpi, let against):
            String(localized: "Keep the marked one: a sharper scan, \(dpi) dpi against \(against).")
        case .colour: String(localized: "Keep the marked one: it is scanned in colour.")
        case .longer(let pages, let against):
            String(localized: "Keep the marked one: it is more complete, \(pages) pages against \(against).")
        case .holds(let pages, let against):
            String(localized: "Keep the marked one: it holds the other, \(pages) pages against \(against).")
        case .newer(let year, let against):
            String(localized: "Keep the marked one: the more recent file, \(String(year)) against \(String(against)).")
        case .smaller: String(localized: "Keep the marked one: the same in all that could be read, in a smaller file.")
        case .unread: String(localized: "Reading the files…")
        }
    }
}

extension LibraryReport.Kind {
    var label: String {
        switch self {
        case .file: String(localized: "Same File")
        case .copy: String(localized: "Same Edition, Another File")
        case .text: String(localized: "Perhaps Another Edition")
        case .edition: String(localized: "Another Edition")
        case .contained: String(localized: "One Inside the Other")
        }
    }
}
