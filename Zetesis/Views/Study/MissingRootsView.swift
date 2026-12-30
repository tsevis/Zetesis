import SwiftUI

/// Under the plants: the works that several of the papers rest on and the library does not have.
struct MissingRootsView: View {
    @Environment(LibraryModel.self) private var model
    @State private var size = CGSize.zero

    /// Under the wood the roots show before the first cards, and cards that go up fade there.
    private static let clear = 74.0

    var body: some View {
        let roots = model.missingRoots, ground = Greenhouse.ground(in: size)
        VStack(spacing: 0) {
            BedCaption(text: Text(roots.isEmpty ? nothing : "Works that three or more of your papers cite, and you do not have."))
                .padding(.top, RoomStrip<Int, EmptyView>.height + 4)
                .frame(maxWidth: .infinity).frame(height: ground, alignment: .top)
            ScrollView {
                LazyVGrid(columns: CardBed.columns, spacing: CardBed.gap) { ForEach(roots) { RootCard(root: $0) } }
                    .padding(.horizontal, CardBed.margin).padding(.top, Self.clear).padding(.bottom, CardBed.margin)
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: CardBed.fading)
                    Color.black
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Greenhouse(part: .bed) }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }

    private var nothing: LocalizedStringKey {
        model.study.find.isEmpty ? "Nothing here yet." : "None of the works you lack has these words."
    }
}

private struct RootCard: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let root: MissingRoots.Root

    var body: some View {
        let work = root.work
        SuggestionCard(title: work.title, byline: [work.author, work.year].filter { !$0.isEmpty }.joined(separator: " · "),
                       isWanted: root.isWanted, answer: { model.answer(root, $0) }) {
            SourcesMenu(title: "Your papers that rest on it: \(root.citing.count)", books: root.citing.compactMap { model.booksByID[$0] }, color: House.accent)
        } bring: {
            if let address = ScholarSearch.address(title: work.title, author: work.author) {
                Button("Look for It") { openURL(address) }.buttonStyle(.borderedProminent).help("Opens Google Scholar in your browser")
            }
        }
    }
}
