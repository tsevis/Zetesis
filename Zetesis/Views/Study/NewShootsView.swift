import SwiftUI

/// Over the plants: papers of the last years that cite several of the library's and are not in it. OpenAlex tells of
/// them, once the person lets Zetesis ask.
struct NewShootsView: View {
    @Environment(LibraryModel.self) private var model
    @State private var size = CGSize.zero

    var body: some View {
        VStack(spacing: 12) {
            if model.shoots.isOnline { found } else { invitation }
        }
        .padding(.top, RoomStrip<Int, EmptyView>.height + 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Greenhouse(part: .bench) }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .task(id: [model.shoots.isOnline, model.study.isReady]) { model.lookForShoots() }
    }

    private var invitation: some View {
        InternetInvitation(title: "Papers that grew from yours", text: ShootDesk.promise) {
            Button("Turn On") { model.shoots.isOnline = true }.buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, CardBed.margin)
    }

    @ViewBuilder
    private var found: some View {
        let shoots = model.newShoots
        ShootsState(isEmpty: shoots.isEmpty)
        ScrollView {
            LazyVGrid(columns: CardBed.columns, spacing: CardBed.gap) { ForEach(shoots) { ShootCard(shoot: $0) } }
                .padding(.horizontal, CardBed.margin).padding(.vertical, 12)
        }
        // The cards end over the wood of the bed.
        .padding(.bottom, Greenhouse.foot(in: size))
    }
}

/// What is shown, or how far the search is, or why there is nothing.
private struct ShootsState: View {
    @Environment(LibraryModel.self) private var model
    let isEmpty: Bool

    var body: some View {
        let shoots = model.shoots
        if let progress = shoots.progress {
            HStack(spacing: 10) {
                ProgressView(value: progress).frame(width: 110)
                Text("Asking OpenAlex what grew from your papers…")
            }
            .font(.callout).padding(.horizontal, 16).padding(.vertical, 8).floating()
        } else if let trouble = shoots.trouble {
            HStack(spacing: 10) {
                Label(trouble, systemImage: "exclamationmark.triangle").lineLimit(3)
                Button("Try Again") { model.lookForShoots(anew: true) }.controlSize(.small)
            }
            .font(.callout).padding(.horizontal, 16).padding(.vertical, 8)
            .floating(in: RoundedRectangle(cornerRadius: 16)).padding(.horizontal, CardBed.margin)
        } else if let kept = shoots.kept {
            BedCaption(text: Text(isEmpty ? nothing : "Later papers that cite two or more of yours, and you do not have."))
                .help("OpenAlex knows \(kept.known) of your papers. Last asked: \(kept.date.formatted(date: .abbreviated, time: .omitted))")
        }
    }

    private var nothing: LocalizedStringKey {
        model.study.find.isEmpty ? "Nothing here yet." : "None of the works you lack has these words."
    }
}

private struct ShootCard: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let shoot: Shoot

    private static let green = Color(.sRGB, red: 0.27, green: 0.45, blue: 0.16)

    var body: some View {
        SuggestionCard(title: shoot.title, byline: shoot.byline, about: shoot.about, isWanted: model.isWanted(shoot), answer: { model.answer(shoot, $0) }) {
            if case .failed(let why) = model.shoots.downloads[shoot.id] {
                Text(why).font(.system(size: 11.5)).foregroundStyle(.red).lineLimit(2).help(Text(verbatim: why))
            } else {
                let sources = model.sources(of: shoot)
                SourcesMenu(title: "It grew from yours: \(sources.count)", books: sources, color: Self.green)
            }
        } bring: {
            bring
        }
    }

    @ViewBuilder
    private var bring: some View {
        switch model.shoots.downloads[shoot.id] {
        case .running:
            ProgressView().controlSize(.small)
            Button("Stop") { model.shoots.stopDownload(shoot) }
        case .done(let file):
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }.buttonStyle(.borderedProminent)
        case .failed, nil:
            if !shoot.arxiv.isEmpty {
                Button("Download the PDF…") { model.shoots.startDownload(shoot) }.buttonStyle(.borderedProminent).help("Brings it from arXiv, where it is free")
            } else if let page = shoot.page {
                Button("To Its Page") { openURL(page) }.buttonStyle(.borderedProminent).help("Opens its page in your browser")
            }
        }
    }
}

extension ShootDesk {
    /// What goes out and what does not, said wherever this is switched on.
    static let promise: LocalizedStringKey =
        "Zetesis asks OpenAlex, an open catalogue of papers, which ones cite yours. For this it sends the numbers (DOI) of your papers, and the titles of those it does not find by a number. Your files, notes and searches stay here. Free pages come from arXiv, one at a time, when you ask."
}
