import SwiftUI

/// At the top of the greenhouse: the papers or the roots that are missing, and finding one.
struct StudyStrip: View {
    @Environment(LibraryModel.self) private var model

    private static let places = [RoomPlace("My Papers", false), RoomPlace("Missing Roots", true)]

    var body: some View {
        @Bindable var study = model.study
        ViewThatFits(in: .horizontal) {
            RoomStrip(places: Self.places, place: $study.showsRoots) { tools }
            HStack(spacing: 10) {
                placesMenu
                Spacer(minLength: 0)
                tools
            }
            .padding(.horizontal, 14)
            .frame(height: RoomStrip<Bool, EmptyView>.height)
        }
    }

    @ViewBuilder
    private var tools: some View {
        @Bindable var study = model.study
        if study.showsRoots { RootsFilter() }
        FindField(text: $study.find)
        PaperTools()
    }

    /// Both places in a menu, for a narrow room.
    private var placesMenu: some View {
        @Bindable var study = model.study
        return Menu {
            Picker("Papers", selection: $study.showsRoots) { ForEach(Self.places) { Text($0.title).tag($0.id) } }
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            StripLabel(text: Text(study.showsRoots ? "Missing Roots" : "My Papers"), isHere: true, opens: true)
        }
        .stripMenu()
    }
}

private extension View {
    /// A menu that looks like the places of the strip.
    func stripMenu() -> some View {
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).padding(3).floating().fixedSize()
    }
}

private struct FindField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Find a Paper", text: $text).textFieldStyle(.plain).onExitCommand { text = "" }
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 11)
        .frame(minWidth: 90, idealWidth: 170, maxWidth: 210)
        .frame(height: 32)
        .floating()
    }
}

/// Which of the missing works are shown.
private struct RootsFilter: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var study = model.study
        Menu {
            Toggle("Only What I Want", isOn: $study.showsOnlyWanted)
            Divider()
            Picker("Topics", selection: $study.rootsTopic) {
                Text("All Topics").tag(String?.none)
                ForEach(model.topicsOfRoots, id: \.self) { Text(verbatim: Topic.displayName($0)).tag(String?.some($0)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            StripLabel(text: study.rootsTopic.map { Text(verbatim: Topic.displayName($0)) } ?? Text(study.showsOnlyWanted ? "Only What I Want" : "All Topics"),
                       isHere: study.rootsTopic != nil || study.showsOnlyWanted, opens: true)
        }
        .stripMenu()
    }
}

/// What is seldom needed.
private struct PaperTools: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var study = model.study
        Menu {
            Button("Copy These as BibTeX") { PaperPasteboard.copy(bibtex: model.listedPapers, of: model) }.disabled(study.showsRoots)
            Divider()
            Toggle("Keep Papers off the Book Shelves", isOn: $study.keepsPapersApart)
        } label: {
            Label("More", systemImage: "ellipsis").labelStyle(.iconOnly).frame(height: 16)
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .roomButtons()
    }
}

extension PaperList.Order {
    var title: LocalizedStringKey {
        switch self {
        case .essential: "The Essential"
        case .newest: "The Newest"
        }
    }
}
