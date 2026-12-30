import SwiftUI

/// The label of a work the library does not have: what it is, why it is here, and what the person says to it.
struct SuggestionCard<Reason: View, Bring: View>: View {
    let title: String, byline: String
    /// Its abstract, where it is known.
    var about = ""
    let isWanted: Bool
    let answer: (StudyRecord.Answer?) -> Void
    @ViewBuilder let reason: Reason
    /// How one comes to it.
    @ViewBuilder let bring: Bring
    @State private var isOpen = false

    static var height: Double { 168 }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if about.isEmpty { heading } else {
                Button { isOpen = true } label: { heading.contentShape(Rectangle()) }.buttonStyle(.plain)
                    .popover(isPresented: $isOpen, arrowEdge: .bottom) { abstract }
            }
            Text(verbatim: byline).font(.system(size: 11.5)).foregroundStyle(Paper.ink.opacity(0.62)).lineLimit(1)
            reason.padding(.top, 2)
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                bring
                Button { answer(isWanted ? nil : .wanted) } label: { Label("I Want It", systemImage: isWanted ? "checkmark" : "plus") }
                    .accessibilityAddTraits(isWanted ? .isSelected : [])
                Spacer(minLength: 0)
                Button("No") { answer(.no) }.help("It does not come back. ⌘Z takes this back.")
            }
            .controlSize(.small)
            .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .foregroundStyle(Paper.ink)
        .background {
            RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: Paper.sheet, startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.3), radius: 7, y: 4)
        }
        .overlay { if isWanted { RoundedRectangle(cornerRadius: 6).strokeBorder(Plant.leaf, lineWidth: 2.5) } }
        // It is paper by night as well.
        .environment(\.colorScheme, .light)
        .contextMenu { Button("Copy the Title") { PaperPasteboard.copy(title) } }
    }

    private var heading: some View {
        Text(title).font(.system(size: 15, weight: .semibold, design: .serif)).lineLimit(3).minimumScaleFactor(0.85)
            .multilineTextAlignment(.leading)
            .help(about.isEmpty ? Text(verbatim: title) : Text("What It Is About"))
    }

    private var abstract: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 15, weight: .semibold, design: .serif))
                Text(about).lineSpacing(3)
            }
            .textSelection(.enabled)
            .padding(16)
        }
        .frame(width: 420)
        .frame(maxHeight: 340)
    }
}

/// Which of the library's papers a card speaks of: a click names them.
struct SourcesMenu: View {
    @Environment(LibraryModel.self) private var model
    let title: LocalizedStringKey
    let books: [Book]
    let color: Color

    var body: some View {
        Menu {
            ForEach(books) { book in Button(model.paperTitle(book)) { model.showPaper(book) } }
        } label: {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(color)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .help("See which they are")
    }
}

/// What a place of the greenhouse holds, in one line that floats over it.
struct BedCaption: View {
    let text: Text

    var body: some View {
        text.font(.system(size: 14, design: .serif)).multilineTextAlignment(.center).lineLimit(2)
            .padding(.horizontal, 16).padding(.vertical, 6)
            .floating()
            .padding(.horizontal, 30)
    }
}

/// How the cards lie, over the earth and under it.
enum CardBed {
    static let columns = [GridItem(.adaptive(minimum: 232, maximum: 320), spacing: 18, alignment: .top)]
    static let gap = 18.0, margin = 26.0, fading = 30.0
}
