import SwiftUI

/// What the pencil case lays over the page: the markers beside chosen words, or a note's card.
struct NoteLayer: View {
    private static let cardSize = CGSize(width: NoteCard.width, height: 190)
    private static let paletteRise: CGFloat = 26
    private static let edge: CGFloat = 12
    let notes: NoteBook
    /// Reads aloud from the chosen words; nil where that is switched off.
    let read: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var cardSize = NoteLayer.cardSize

    var body: some View {
        GeometryReader { geometry in
            if let open = notes.open {
                NoteCard(notes: notes, open: open)
                    .id(ObjectIdentifier(open.note))
                    .onGeometryChange(for: CGSize.self, of: \.size) { cardSize = $0 }
                    .position(MenuPlace.middle(of: cardSize, at: CGPoint(x: open.anchor.midX - cardSize.width / 2 - Self.edge, y: open.anchor.maxY - Self.edge + 6),
                                               in: geometry.size, gap: Self.edge))
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            } else if let pick = notes.pick {
                NotePalette(notes: notes, read: read)
                    .position(x: min(max(pick.midX, NotePalette.width / 2), max(geometry.size.width - NotePalette.width / 2, NotePalette.width / 2)),
                              y: max(pick.minY - Self.paletteRise, Self.paletteRise))
                    .transition(.opacity)
            }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.15), value: notes.pick)
    }
}

/// The markers, held out beside the words the reader has chosen.
struct NotePalette: View {
    static let width: CGFloat = 246
    let notes: NoteBook
    let read: (() -> Void)?

    var body: some View {
        HStack(spacing: 9) {
            ForEach(NoteColour.allCases) { colour in
                Button { notes.mark(colour) } label: {
                    Circle().fill(Color(nsColor: colour.ink)).frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.black.opacity(0.18)))
                }
                .help("Mark in \(colour.name)")
                .accessibilityLabel(colour.name)
            }
            Divider().frame(height: 18)
            Button { notes.mark(.blue, as: .underline) } label: { Image(systemName: "underline") }
                .help("Underline")
            Button { notes.mark(.yellow, writing: true) } label: { Image(systemName: "note.text.badge.plus") }
                .help("Mark, and write a note about it")
            if let read {
                Button(action: read) { Image(systemName: "headphones") }
                    .help("Read Aloud from Here")
                    .accessibilityLabel("Read Aloud from Here")
            }
        }
        .buttonStyle(.plain)
        .font(.callout.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
    }
}

/// A note, open: a slip of yellow paper stuck by the place it speaks of.
struct NoteCard: View {
    static let width: CGFloat = 256
    private static let paper = Color(.sRGB, red: 1, green: 0.95, blue: 0.62)
    private static let glue = Color(.sRGB, red: 0.98, green: 0.89, blue: 0.45)
    let notes: NoteBook
    let open: NoteBook.Open
    @State private var text: String
    @FocusState private var isWriting: Bool

    init(notes: NoteBook, open: NoteBook.Open) {
        self.notes = notes
        self.open = open
        _text = State(initialValue: open.note.contents ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !open.quote.isEmpty {
                Text(verbatim: "“\(open.quote)”").font(.caption).italic().lineLimit(3).foregroundStyle(.black.opacity(0.55))
            }
            if notes.canWrite {
                TextEditor(text: $text)
                    .font(.callout)
                    .scrollContentBackground(.hidden)
                    .focused($isWriting)
                    .frame(height: 92)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Write a note…").font(.callout).foregroundStyle(.black.opacity(0.35))
                                .padding(.leading, 5).allowsHitTesting(false)
                        }
                    }
                tools
            } else {
                Text(text.isEmpty ? String(localized: "Nothing is written on this note.") : text)
                    .font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                Text("This file cannot be changed, so its notes can only be read.").font(.caption2).foregroundStyle(.black.opacity(0.5))
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 20)
        .padding(.bottom, 10)
        .frame(width: Self.width)
        .background(alignment: .top) { Self.glue.frame(height: 12) }
        .background(Self.paper)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .shadow(color: .black.opacity(0.32), radius: 10, y: 6)
        .foregroundStyle(.black.opacity(0.85))
        .environment(\.colorScheme, .light)
        .onChange(of: text) { _, words in notes.write(words) }
        .onAppear { isWriting = text.isEmpty }
    }

    private var tools: some View {
        HStack(spacing: 7) {
            ForEach(NoteColour.allCases) { colour in
                Button { notes.tint(colour) } label: {
                    Circle().fill(Color(nsColor: colour.ink)).frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(.black.opacity(0.25)))
                }
                .accessibilityLabel(colour.name)
            }
            Spacer(minLength: 0)
            Button { notes.remove() } label: { Image(systemName: "trash") }.help("Take this note off the page")
            Button("Done") { notes.close() }.fontWeight(.semibold)
        }
        .buttonStyle(.plain)
        .font(.callout)
        .disabled(!notes.canWrite)
    }
}

/// Every note in the book, in a slip at the side of the room: the reader's own and the ones made elsewhere.
struct NotesSlip: View {
    static let width: CGFloat = 250
    let notes: NoteBook

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Notes in this book: \(notes.lines.count)").font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 14).padding(.bottom, 6)
            List(notes.lines) { line in
                Button { notes.go(to: line) } label: {
                    HStack(alignment: .top, spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(line.colour).frame(width: 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Label("p. \(line.page)", systemImage: line.symbol).font(.callout.bold())
                            if !line.text.isEmpty { Text(line.text).font(.caption).lineLimit(4) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .scrollContentBackground(.hidden)
            .overlay {
                if notes.lines.isEmpty {
                    Text("Choose some words to mark them, or stick a note on the page.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(24)
                }
            }
        }
    }
}

/// The pencil case's place in the slip at the foot of the room.
struct NoteFoot: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let notes: NoteBook
    @Binding var showsNotes: Bool

    var body: some View {
        HStack(spacing: 8) {
            Divider().frame(height: 14)
            Button { notes.isPlacing.toggle() } label: {
                Image(systemName: "note.text.badge.plus").foregroundStyle(notes.isPlacing ? House.accent : .primary)
            }
            .disabled(!notes.canWrite)
            .help(notes.canWrite ? String(localized: "Stick a note on the page") : String(localized: "This file cannot be changed"))
            .accessibilityLabel("Stick a note on the page")
            Button { withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.2)) { showsNotes.toggle() } } label: {
                Label { Text(verbatim: String(notes.lines.count)) } icon: { Image(systemName: "list.bullet.rectangle") }
                    .labelStyle(.titleAndIcon)
            }
            .help("The notes in this book")
            .accessibilityLabel("The notes in this book")
            state
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var state: some View {
        switch notes.saving {
        case .clean: EmptyView()
        case .changed, .saving:
            Image(systemName: "pencil.line").foregroundStyle(.secondary).help("Writing the notes into the book’s file…")
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                .help("The notes could not be written into the book’s file. They are kept until this window closes.")
        }
    }
}
