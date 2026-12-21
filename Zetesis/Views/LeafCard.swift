import SwiftUI

/// A book leafed through beside its place: its pages turn by themselves, or follow the pointer across them.
struct LeafCard: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let desk: LeafDesk
    let book: Book
    @State private var isFollowing = false

    static let size = CGSize(width: 252, height: 396)
    private static let paper = CGSize(width: 228, height: 316)
    private static let pause = Duration.milliseconds(1100)

    private var leaf: Leaf? { desk.leaves.indices.contains(desk.shown) ? desk.leaves[desk.shown] : nil }

    var body: some View {
        VStack(spacing: 8) {
            pages
            track
            footer
        }
        .padding(12)
        .frame(width: Self.size.width, height: Self.size.height)
        // The shadow is the card's alone: on the whole view every page under the first would cast one too.
        .background {
            RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .windowBackgroundColor))
                .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
        }
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onHover { $0 ? desk.enterCard() : desk.leaveCard() }
        .task(id: isFollowing) { await turnPages() }
    }

    /// The pages lie on top of each other, and those already seen are turned over at the spine.
    private var pages: some View {
        ZStack {
            ForEach(desk.leaves) { leaf in
                let isTurned = leaf.id < desk.shown
                LeafPage(leaf: leaf, size: Self.paper)
                    .rotation3DEffect(.degrees(isTurned && !reducesMotion ? -100 : 0), axis: (x: 0, y: 1, z: 0),
                                      anchor: .leading, perspective: 0.35)
                    .opacity(isTurned ? 0 : 1)
                    .zIndex(-Double(leaf.id))
            }
        }
        .frame(width: Self.paper.width, height: Self.paper.height)
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.4), value: desk.shown)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            guard case .active(let point) = phase else { return isFollowing = false }
            isFollowing = true
            let at = LeafPlan.leaf(at: point.x / Self.paper.width, of: desk.leaves.count)
            if at != desk.shown { desk.shown = at }
        }
        .onTapGesture { read() }
        .help("Read")
    }

    /// How far into the pages shown.
    private var track: some View {
        HStack(spacing: 3) {
            ForEach(desk.leaves) { leaf in
                Capsule().fill(leaf.id == desk.shown ? Color.accentColor : Color.secondary.opacity(0.3)).frame(height: 3)
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if let leaf { Text("p. \(leaf.page)").font(.callout.monospacedDigit()).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
            if let pdf = Acrobat.pdf(of: book, in: model.library) {
                Button { open { Acrobat.open(pdf) } } label: { Text(verbatim: "Acrobat") }.help("Open in Acrobat")
            }
            Button("Read") { read() }.buttonStyle(.borderedProminent)
        }
        .controlSize(.small)
        .lineLimit(1)
    }

    private func turnPages() async {
        while !isFollowing {
            try? await Task.sleep(for: Self.pause)
            guard !Task.isCancelled else { return }
            if desk.leaves.count > 1 { desk.shown = (desk.shown + 1) % desk.leaves.count }
        }
    }

    private func read() {
        guard let leaf else { return }
        open {
            openWindow(id: ReaderTarget.windowID,
                       value: model.readerTarget(for: book, page: leaf.page, rowid: leaf.rowid))
        }
    }

    private func open(_ action: () -> Void) {
        action()
        desk.close()
    }
}

private struct LeafPage: View {
    let leaf: Leaf
    let size: CGSize

    var body: some View {
        content
            .overlay(alignment: .leading) {
                // The fold at the spine.
                LinearGradient(colors: [.black.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.black.opacity(0.12)))
            .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private var content: some View {
        switch leaf.content {
        case .picture(let image):
            Image(decorative: image, scale: 1).resizable().scaledToFit()
        case .text(let text):
            Text(text)
                .font(.system(size: 9, design: .serif))
                .foregroundStyle(.black)
                .padding(16)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .background(.white)
        }
    }
}

extension View {
    /// Shows the card of the book under the pointer over these shelves or this list.
    func leafsThrough(_ desk: LeafDesk) -> some View {
        coordinateSpace(.named(LeafDesk.space))
            .environment(desk)
            .onScrollPhaseChange { _, phase in if phase != .idle { desk.close() } }
            .overlay {
                GeometryReader { area in
                    if let book = desk.book, !desk.leaves.isEmpty {
                        let at = LeafPlan.origin(of: LeafCard.size, beside: desk.place, in: area.size)
                        LeafCard(desk: desk, book: book)
                            .id(book.id)
                            .offset(x: at.x, y: at.y)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.15), value: desk.leaves.isEmpty)
            }
            .onDisappear { desk.close() }
    }

    /// A row of a list whose book can be leafed through.
    func leafed(_ book: Book) -> some View { modifier(LeafedRow(book: book)) }
}

/// Where a row is, kept without drawing anything again while it scrolls.
@MainActor
final class LeafPlace {
    var frame = CGRect.zero
}

private struct LeafedRow: ViewModifier {
    @Environment(LibraryModel.self) private var model
    @Environment(LeafDesk.self) private var desk
    let book: Book
    @State private var place = LeafPlace()

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(LeafDesk.space)) } action: { place.frame = $0 }
            .onHover { $0 ? desk.enter(book, at: place.frame, model: model) : desk.leave(book.id) }
    }
}
