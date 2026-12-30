import SwiftUI

/// At the top of the greenhouse: the papers, what grew from them or the roots that are missing, and finding one.
struct StudyStrip: View {
    @Environment(LibraryModel.self) private var model

    private static let places = [RoomPlace("My Papers", StudyDesk.Bench.mine), RoomPlace("New Shoots", .shoots), RoomPlace("Missing Roots", .roots)]

    var body: some View {
        @Bindable var study = model.study
        ViewThatFits(in: .horizontal) {
            RoomStrip(places: Self.places, place: $study.bench) { tools }
            HStack(spacing: 10) {
                placesMenu
                Spacer(minLength: 0)
                tools
            }
            .padding(.horizontal, 14)
            .frame(height: RoomStrip<StudyDesk.Bench, EmptyView>.height)
        }
    }

    @ViewBuilder
    private var tools: some View {
        @Bindable var study = model.study
        if study.bench != .mine { SuggestionFilter() }
        FindField(text: $study.find)
        PaperTools()
    }

    /// Both places in a menu, for a narrow room.
    private var placesMenu: some View {
        @Bindable var study = model.study
        return Menu {
            Picker("Papers", selection: $study.bench) { ForEach(Self.places) { Text($0.title).tag($0.id) } }
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            StripLabel(text: Text(Self.places.first { $0.id == study.bench }?.title ?? "My Papers"), isHere: true, opens: true)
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

/// Which of the works the library lacks are shown.
private struct SuggestionFilter: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var study = model.study
        Menu {
            Toggle("Only What I Want", isOn: $study.showsOnlyWanted)
            Divider()
            Picker("Topics", selection: $study.suggestedTopic) {
                Text("All Topics").tag(String?.none)
                ForEach(model.suggestedTopics, id: \.self) { Text(verbatim: Topic.displayName($0)).tag(String?.some($0)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            StripLabel(text: study.suggestedTopic.map { Text(verbatim: Topic.displayName($0)) } ?? Text(study.showsOnlyWanted ? "Only What I Want" : "All Topics"),
                       isHere: study.suggestedTopic != nil || study.showsOnlyWanted, opens: true)
        }
        .stripMenu()
    }
}

/// What is seldom needed.
private struct PaperTools: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var study = model.study
        @Bindable var shoots = model.shoots
        Menu {
            if study.bench == .shoots && shoots.isOnline {
                Button("Look Again") { model.lookForShoots(anew: true) }.disabled(shoots.progress != nil)
                Toggle("Ask OpenAlex", isOn: $shoots.isOnline)
                Divider()
            }
            Button("Copy These as BibTeX") { PaperPasteboard.copy(bibtex: model.listedPapers, of: model) }.disabled(study.bench != .mine)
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
