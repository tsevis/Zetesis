import SwiftUI

/// Books that wait for a topic. One stands on the long table, beside the drawers it could go in; under it the
/// carts that hold books, and the groups that could have a topic of their own.
struct SortingTable: View {
    @Environment(LibraryModel.self) private var model
    /// Books put off, the last one last.
    @State private var later: [Int64] = []

    private static let widest = 1040.0
    private static let columns = [GridItem(.adaptive(minimum: 400), spacing: 24, alignment: .top)]

    var body: some View {
        let deck = SortingDeck(model.suggestions, later: later), carts = model.carts, groups = model.proposedGroups
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                if let advice = deck.current, let book = model.booksByID[advice.book] {
                    ZStack {
                        BookInFront(book: book, advice: advice, deck: deck) { later = deck.puttingOff(book.id) }
                            .id(book.id)
                            .transition(.asymmetric(insertion: .offset(x: -50).combined(with: .opacity),
                                                    removal: .offset(x: 90).combined(with: .scale(scale: 0.94)).combined(with: .opacity)))
                    }
                    .animation(.smooth(duration: 0.24), value: book.id)
                }
                if !carts.isEmpty {
                    heading("On the Carts")
                    LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 30) {
                        ForEach(Array(carts.enumerated()), id: \.element.topic) { index, cart in
                            SortingCart(topic: cart.topic, books: cart.books, number: index + 1)
                        }
                    }
                }
                if !groups.isEmpty {
                    heading("Could Be Topics")
                    LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 18) {
                        ForEach(groups) { group in SortingCard { GroupCard(group: group) } }
                    }
                }
            }
            .padding(.top, 16)
            .padding(.bottom, 36)
            .padding(.horizontal, 32)
            .frame(maxWidth: Self.widest)
            .frame(maxWidth: .infinity)
        }
        // The table runs on under a scroll bar.
        .scrollClipDisabled()
        .background { if deck.advice.isEmpty && groups.isEmpty && carts.isEmpty { TableAtRest() } }
    }

    private func heading(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 20, weight: .semibold, design: .serif)).padding(.bottom, -20).accessibilityAddTraits(.isHeader)
    }
}

/// A sheet on the table with one matter on it.
private struct SortingCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoomCard(), in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.06)) }
    }
}

/// The book in question on the table, and beside it the drawers it could go in, the likeliest first.
private struct BookInFront: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme
    let book: Book
    let advice: TopicAdvice
    let deck: SortingDeck
    let putOff: () -> Void

    private static let cover = 300.0, stand = 230.0, drawer = 270.0, words = 300.0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 32) {
                standing
                drawers
                words.frame(width: Self.words, alignment: .leading).padding(.bottom, LongTable.clear)
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 26) {
                words
                HStack(alignment: .bottom, spacing: 30) {
                    standing
                    drawers
                }
            }
        }
        .padding(.bottom, LongTable.under)
        .background(alignment: .bottom) { LongTable() }
        .task(id: book.key) {
            model.covers.want([book.key], shelf: CoverDesk.tableShelf)
            if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        }
        .onDisappear { model.covers.want([], shelf: CoverDesk.tableShelf) }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Which Topic? · \(deck.advice.count)").font(.callout.weight(.semibold)).foregroundStyle(House.accent).monospacedDigit()
            Text(book.title).font(.system(size: 25, weight: .semibold, design: .serif)).lineLimit(3).padding(.top, 8)
            if !book.author.isEmpty { Text(book.author).font(.title3).foregroundStyle(.secondary).lineLimit(1).padding(.top, 3) }
            choices.padding(.top, 20)
        }
    }

    private var standing: some View {
        CartCover(book: book, height: Self.cover, isSelected: model.selectedBookIDs == [book.id])
            .frame(minWidth: Self.stand, minHeight: Self.cover, alignment: .bottom)
            .fixedSize()
            .shadow(color: .black.opacity(0.28), radius: 10, x: 5, y: 3)
            .gesture(TapGesture(count: 2).onEnded {
                openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
            })
            .simultaneousGesture(TapGesture().onEnded { model.selectedBookIDs = [book.id] })
            .help("Click to see what is in it. Double-click to read it.")
    }

    private static let gap = 3.0

    private var drawers: some View {
        VStack(spacing: Self.gap) {
            ForEach(advice.choices.filter { $0.topic != book.topic }, id: \.topic) { choice in
                Button { model.setTopic(choice.topic, for: book) } label: {
                    FileDrawer(name: Topic.displayName(choice.topic), count: model.count(inTopic: choice.topic))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: Self.drawer)
        .padding(7)
        .background(Stage.wood(colorScheme), in: RoundedRectangle(cornerRadius: 6))
        .shadow(color: .black.opacity(0.32), radius: 9, x: 5, y: 3)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(Topic.isUnsorted(book.topic) ? "Leave Unsorted" : "Keep in \(Topic.displayName(book.topic))") { model.keepTopic(of: book) }
            if deck.advice.count > 1 { Button("Later", action: putOff) }
            if deck.alike.count > 1, let topic = advice.choices.first?.topic {
                Button("Move All \(deck.alike.count) to \(Topic.displayName(topic))") { model.acceptAll(deck.alike) }
                    .help("They stay marked as sorted automatically")
            }
        }
        .roomButtons()
        .controlSize(.large)
        .lineLimit(1)
    }
}
