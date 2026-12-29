import SwiftUI

/// A cart with books standing on it, as long as they need. More books than the window has room for are
/// reached by scrolling, or with the arrows at its ends. The pointer on the handle brings out the
/// button for all the books; pressing it lets the brakes go, and where shelves stand above the cart
/// each book goes over to its place on them (BookFlights).
struct CartTray<BookView: View>: View {
    @Environment(LibraryModel.self) private var model
    @Environment(BookFlights.self) private var flights: BookFlights?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The books from left to right.
    let books: [Book]
    let bookHeight: Double
    var total: CartTotal?
    @ViewBuilder let view: (Book) -> BookView

    @State private var width = 0.0
    /// The width the books need.
    @State private var needed = 0.0
    /// The first book in view.
    @State private var leading: Int64?
    @State private var reach = Reach()
    @State private var overHandle = false
    @State private var overButton = false
    @State private var isOffered = false
    /// Counts the times the handle itself was pressed, which also brings the button out.
    @State private var presses = 0
    @State private var stage = Stage.standing
    /// Counts the times the handle's button was pressed.
    @State private var departures = 0

    /// Where the books show between the cart's ends, in the window.
    @State private var opening = CGRect.zero

    private enum Stage {
        case standing
        /// The handle is pressed down and the brakes let go.
        case braked
        /// The books are in the air, and no longer drawn here.
        case emptied
    }

    /// Which way there are more books than are in view.
    private struct Reach: Equatable {
        var back = false, on = false
    }

    /// Books an arrow moves the cart by.
    private static var step: Int { 4 }
    private static var arrowSide: Double { 26 }
    /// Between the cart's ends and its first and last book.
    private static var inset: Double { 2 }
    /// How long the button stays once the pointer has left the handle.
    private static var linger: Duration { .milliseconds(350) }
    /// How long the button waits when the handle was pressed with no pointer on it.
    private static var patience: Duration { .seconds(6) }
    /// How long the handle stays down before the books leave, and how long the cart has to stop
    /// drawing them before they are moved.
    private static var brakes: Duration { .milliseconds(180) }
    private static var handover: Duration { .milliseconds(40) }

    var body: some View {
        let length = length
        ZStack(alignment: .bottomLeading) {
            CartFrame(length: length, bookHeight: bookHeight, rolled: books.isEmpty ? -CartRoll.way(length) : 0)
            shelf.frame(width: length - 2 * Self.inset)
                .padding(.leading, CartFrame.left + Self.inset)
                .padding(.bottom, CartFrame.under)
        }
        .overlay(alignment: .topLeading) { handle(length) }
        // Left without a book, the cart draws in and rolls away to the left.
        .offset(x: books.isEmpty ? -CartRoll.way(length) : 0)
        .animation(.easeIn(duration: CartRoll.time), value: books.isEmpty)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: CartFrame.height(bookHeight))
        // A cart that rolls away goes out of sight at the window's edge, not over what is beside it.
        .clipShape(CartSides())
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .topLeading) { offer(length) }
        .animation(.snappy(duration: 0.32), value: length)
        .animation(.spring(duration: 0.28, bounce: 0.35), value: isOffered)
        .task(id: overHandle || overButton) { await followPointer() }
        .task(id: presses) { await putAway() }
        .task(id: departures) { await sendOff() }
    }

    /// As long as the books need, between the shortest a cart folds to and the room the window has.
    private var length: Double {
        let longest = max(width - CartFrame.left - CartFrame.right, CartFrame.shortest)
        return min(max(needed + 2 * Self.inset, CartFrame.shortest), longest)
    }

    private var shelf: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(books) { book in
                    view(book)
                        .opacity(stage == .emptied && total?.books.contains(book.id) == true ? 0 : 1)
                        // A book put on the shelf goes up to it.
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .top).combined(with: .opacity)))
                }
            }
            .scrollTargetLayout()
            .onGeometryChange(for: Double.self) { $0.size.width } action: { needed = $0 }
        }
        .scrollPosition(id: $leading, anchor: .leading)
        .scrollIndicators(.never)
        .onScrollGeometryChange(for: Reach.self) { scroll in
            Reach(back: scroll.contentOffset.x > 1,
                  on: scroll.contentOffset.x + scroll.containerSize.width < scroll.contentSize.width - 1)
        } action: { _, new in reach = new }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { opening = $0 }
        // Cut at the cart's ends only: a book put on the shelf leaves over the top.
        .scrollClipDisabled()
        .clipShape(CartSides())
        .allowsHitTesting(stage == .standing)
        // Beside the books, halfway up them: lower down they would cover the wheels.
        .overlay(alignment: .bottom) { arrows.padding(.bottom, bookHeight / 2 - Self.arrowSide / 2) }
    }

    private func handle(_ length: Double) -> some View {
        let place = CartFrame.handlePlace(length: length, bookHeight: bookHeight)
        return Button {
            isOffered = true
            presses += 1
        } label: {
            CartHandle(mood: handleMood)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { overHandle = $0 }
        .allowsHitTesting(total != nil && stage == .standing)
        .accessibilityLabel(total?.title ?? "")
        .accessibilityHidden(total == nil)
        .offset(x: place.x, y: place.y)
    }

    private var handleMood: CartHandle.Mood {
        switch stage {
        case .braked, .emptied: .pressed
        case .standing: isOffered ? .pointed : total == nil ? .still : .waiting
        }
    }

    /// The button for all the books, over the handle; it stays inside the window on a short cart.
    @ViewBuilder
    private func offer(_ length: Double) -> some View {
        if let total, isOffered, stage == .standing {
            let edge = min(CartFrame.left + length + CartFrame.right, width) - 6
            Button {
                isOffered = false
                departures += 1
            } label: {
                Label(total.title, systemImage: "arrow.up.to.line").font(.body.weight(.semibold)).padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
            .fixedSize()
            .onHover { overButton = $0 }
            .help(total.help ?? total.title)
            .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
            // Its right edge over the handle's; a cart shorter than the button has it start at the left.
            .frame(minWidth: edge, alignment: .trailing)
        }
    }

    /// The button comes with the pointer and stays a moment after it, long enough to be reached.
    private func followPointer() async {
        if overHandle || overButton {
            isOffered = total != nil
        } else {
            try? await Task.sleep(for: Self.linger)
            if !Task.isCancelled { isOffered = false }
        }
    }

    /// A button brought out without the pointer, as VoiceOver does, has no pointer to leave with.
    private func putAway() async {
        guard presses > 0 else { return }
        try? await Task.sleep(for: Self.patience)
        if !Task.isCancelled, !overHandle, !overButton { isOffered = false }
    }

    /// The handle goes down and the brakes let go. Under shelves, the books then leave for their places
    /// on them: they are handed to the shelves' flights, and the cart stops drawing them a moment before
    /// they are moved, so that no book is seen twice. Elsewhere they go up as a single book does.
    private func sendOff() async {
        guard departures > 0, let total else { return }
        if !reduceMotion {
            stage = .braked
            try? await Task.sleep(for: Self.brakes)
            if total.isShelved, let flights {
                flights.launch(books.filter { total.books.contains($0.id) }, within: opening, covers: model.covers)
                stage = .emptied
                try? await Task.sleep(for: Self.handover)
            }
        }
        total.run()
        stage = .standing
    }

    private var arrows: some View {
        HStack {
            arrow("chevron.left", "Earlier books on the cart", by: -Self.step).opacity(reach.back ? 1 : 0).disabled(!reach.back)
            Spacer()
            arrow("chevron.right", "More books on the cart", by: Self.step).opacity(reach.on ? 1 : 0).disabled(!reach.on)
        }
        .padding(.horizontal, 4)
    }

    private func arrow(_ symbol: String, _ help: LocalizedStringKey, by step: Int) -> some View {
        Button {
            let from = books.firstIndex { $0.id == leading } ?? 0
            withAnimation(.snappy(duration: 0.3)) { leading = books[min(max(from + step, 0), books.count - 1)].id }
        } label: {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                .frame(width: Self.arrowSide, height: Self.arrowSide)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// An empty cart rolling out of the window.
enum CartRoll {
    /// Seconds it takes.
    static let time = 0.45

    /// How far a cart of this length goes to be out of sight, its handle and its shadow too.
    static func way(_ length: Double) -> Double { CartFrame.left + length + CartFrame.right + 24 }
}

/// A view's own width, and no limit above or below it.
private struct CartSides: Shape {
    private static let far = 2000.0

    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -Self.far)) }
}
