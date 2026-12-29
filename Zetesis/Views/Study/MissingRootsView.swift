import SwiftUI

/// Under the plants: the works that several of the papers rest on and the library does not have.
struct MissingRootsView: View {
    @Environment(LibraryModel.self) private var model
    @State private var size = CGSize.zero

    private static let columns = [GridItem(.adaptive(minimum: 232, maximum: 320), spacing: 18, alignment: .top)]
    private static let margin = 26.0
    /// Under the wood the roots show before the first cards, and cards that go up fade there.
    private static let clear = 74.0, fading = 30.0

    var body: some View {
        let roots = model.missingRoots, ground = Greenhouse.ground(in: size)
        VStack(spacing: 0) {
            Text(roots.isEmpty ? nothing : "Works that three or more of your papers cite, and you do not have.")
                .font(.system(size: 14, design: .serif)).multilineTextAlignment(.center).lineLimit(2)
                .padding(.horizontal, 16).padding(.vertical, 6)
                .floating()
                .padding(.horizontal, 30)
                .padding(.top, RoomStrip<Int, EmptyView>.height + 4)
                .frame(maxWidth: .infinity).frame(height: ground, alignment: .top)
            ScrollView {
                LazyVGrid(columns: Self.columns, spacing: 18) { ForEach(roots) { RootCard(root: $0) } }
                    .padding(.horizontal, Self.margin).padding(.top, Self.clear).padding(.bottom, Self.margin)
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Self.fading)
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

/// A work that is missing: why it is here, and what the person says to it.
private struct RootCard: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let root: MissingRoots.Root

    private static let height = 168.0

    var body: some View {
        let work = root.work
        VStack(alignment: .leading, spacing: 4) {
            Text(work.title).font(.system(size: 15, weight: .semibold, design: .serif)).lineLimit(3).minimumScaleFactor(0.85)
                .help(Text(verbatim: work.title))
            Text(verbatim: [work.author, work.year].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.system(size: 11.5)).foregroundStyle(Paper.ink.opacity(0.62)).lineLimit(1)
            citing.padding(.top, 2)
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                if let address = ScholarSearch.address(title: work.title, author: work.author) {
                    Button("Look for It") { openURL(address) }.buttonStyle(.borderedProminent).help("Opens Google Scholar in your browser")
                }
                Button { model.answer(root, root.isWanted ? nil : .wanted) } label: {
                    Label("I Want It", systemImage: root.isWanted ? "checkmark" : "plus")
                }
                .accessibilityAddTraits(root.isWanted ? .isSelected : [])
                Spacer(minLength: 0)
                Button("No") { model.answer(root, .no) }.help("It does not come back. ⌘Z takes this back.")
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
        .overlay { if root.isWanted { RoundedRectangle(cornerRadius: 6).strokeBorder(Plant.leaf, lineWidth: 2.5) } }
        // It is paper by night as well.
        .environment(\.colorScheme, .light)
        .contextMenu { Button("Copy the Title") { PaperPasteboard.copy(work.title) } }
    }

    private var citing: some View {
        Menu {
            ForEach(root.citing.compactMap { model.booksByID[$0] }) { book in
                Button(model.paperTitle(book)) { model.showPaper(book) }
            }
        } label: {
            Text("Your papers that rest on it: \(root.citing.count)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(.sRGB, red: 0.56, green: 0.35, blue: 0.14))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .help("See which they are")
    }
}
