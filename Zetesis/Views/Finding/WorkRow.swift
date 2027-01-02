import SwiftUI

/// A work of the internet or of the wanted: what it is, what the library knows of it, and what can be done.
struct WorkRow<Note: View>: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let work: FoundWork
    let isWanted: Bool
    /// The library's own copy says this over its title.
    let ownLabel: LocalizedStringKey
    @ViewBuilder let note: Note

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: work.title).font(.system(size: 15, weight: .medium, design: .serif)).lineLimit(3).textSelection(.enabled)
                if !work.byline.isEmpty { Text(verbatim: work.byline).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
                facts
                note
            }
            Spacer(minLength: 8)
            buttons.controlSize(.small).fixedSize()
        }
        .padding(12)
        .background { RoundedRectangle(cornerRadius: 8).fill(RoomCard()) }
        .contextMenu {
            WindowBookMenu(book: work.asBook, copy: nil)
            Button("Copy Citation") { PaperPasteboard.copy(PaperCitation(work).text) }
        }
    }

    private var facts: some View {
        HStack(spacing: 10) {
            if let own = model.ownBook(of: work) {
                Button { model.goTo(own) } label: {
                    Label { Text(ownLabel) + Text(verbatim: " \(own.title)") } icon: { Image(systemName: "checkmark.circle.fill") }.lineLimit(1)
                }
                .buttonStyle(.houseLink).help(Text(verbatim: own.title))
            }
            if let count = model.citations(of: work) { Text("Cited by \(count) of your books").foregroundStyle(.secondary) }
            if work.isFree { Label("Free to read", systemImage: "gift").foregroundStyle(.secondary) }
        }
        .font(.system(size: 12))
    }

    private var buttons: some View {
        HStack(spacing: 6) {
            if let page = work.page { Button("To Its Page") { openURL(page) }.help("Opens its page in your browser") }
            Menu("Look for It") { WindowBookMenu(book: work.asBook, copy: nil) }.menuStyle(.button)
            WantButton(work: work, known: isWanted)
        }
    }
}

/// A page of rows on the wall of the shop, under its strip.
struct WorkPage<Rows: View>: View {
    @ViewBuilder let rows: Rows

    private static var widest: Double { 860 }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) { rows }
                .padding(20)
                .frame(maxWidth: Self.widest)
                .background { RoundedRectangle(cornerRadius: 10).fill(RoomTrim()).shadow(color: .black.opacity(0.12), radius: 8, y: 3) }
                .padding(.horizontal, 20).padding(.bottom, 20)
                .frame(maxWidth: .infinity)
        }
        .contentMargins(.top, RoomStrip<Int, EmptyView>.height + 6, for: .scrollContent)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { RoomWall() }
    }
}

/// Puts a work on the list of the wanted, or takes it off.
struct WantButton: View {
    @Environment(LibraryModel.self) private var model
    let work: FoundWork
    /// Whether it is wanted, where that was worked out already.
    var known: Bool?

    var body: some View {
        let isWanted = known ?? model.isWanted(work)
        Button { isWanted ? model.unwant(work) : model.want(work) } label: { Label("I Want It", systemImage: isWanted ? "checkmark" : "plus") }
            .accessibilityAddTraits(isWanted ? .isSelected : [])
    }
}
