import SwiftUI

/// Over the wall of papers: finding one, which of them stand there, and in what order.
struct PaperStrip: View {
    var body: some View {
        // As much in the open as the room is wide.
        ViewThatFits(in: .horizontal) {
            StripRow(topics: 2, isShort: false)
            StripRow(topics: 1, isShort: false)
            StripRow(topics: 0, isShort: false)
            StripRow(topics: 0, isShort: true)
            StripRow(topics: nil, isShort: true)
        }
        .padding(.horizontal, 14)
        .frame(height: RoomStrip<Int, EmptyView>.height)
    }
}

private struct StripRow: View {
    @Environment(LibraryModel.self) private var model
    /// Topics with a button of their own; nil when all the places are in one menu.
    let topics: Int?
    let isShort: Bool

    var body: some View {
        @Bindable var study = model.study
        HStack(spacing: 10) {
            FindField(text: $study.find, width: isShort ? 130 : 190)
            if let topics { PlacePicker(open: topics) } else { PlaceMenu() }
            Spacer(minLength: 4)
            if study.place != .missing { orders }
            PaperTools()
        }
    }

    @ViewBuilder
    private var orders: some View {
        @Bindable var study = model.study
        if isShort {
            Picker("Order", selection: $study.order) { ForEach(PaperWall.Order.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize()
        } else {
            HStack(spacing: 2) {
                ForEach(PaperWall.Order.allCases) { order in
                    Button { study.order = order } label: { StripLabel(text: Text(order.title), isHere: study.order == order) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(study.order == order ? .isSelected : [])
                }
            }
            .padding(3)
            .floating()
        }
    }
}

private struct FindField: View {
    @Binding var text: String
    let width: Double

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
        .frame(width: width, height: 32)
        .floating()
    }
}

/// All the papers, those of a topic, those kept for later, and the works that are missing.
private struct PlacePicker: View {
    @Environment(LibraryModel.self) private var model
    /// Topics with a button of their own; the others are in a menu.
    let open: Int

    var body: some View {
        let topics = model.paperTopics
        let own = Array(topics.prefix(open)), others = Array(topics.dropFirst(open))
        let later = model.papersKept, missing = model.missingWorks.count
        HStack(spacing: 2) {
            button(.all, Text("All"))
            ForEach(own, id: \.name) { topic in
                button(.topic(topic.name), Text(verbatim: "\(Topic.displayName(topic.name)) \(topic.count)"))
            }
            if !others.isEmpty { menu(others, isRest: !own.isEmpty) }
            if later > 0 || model.study.place == .later { button(.later, Text("For Later \(later)")) }
            if missing > 0 { button(.missing, Text("You Lack \(missing)")).help("Works that three or more of your papers cite, and you do not have") }
        }
        .padding(3)
        .floating()
        .fixedSize()
    }

    private func button(_ place: PaperWall.Place, _ text: Text) -> some View {
        let isHere = model.study.place == place
        return Button { model.study.place = place } label: { StripLabel(text: text, isHere: isHere) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isHere ? .isSelected : [])
    }

    private func menu(_ topics: [(name: String, count: Int)], isRest: Bool) -> some View {
        let here = topics.first { model.study.place == .topic($0.name) }?.name
        return Menu {
            ForEach(topics, id: \.name) { topic in
                Button("\(Topic.displayName(topic.name)) (\(topic.count))") { model.study.place = .topic(topic.name) }
            }
        } label: {
            StripLabel(text: here.map { Text(verbatim: Topic.displayName($0)) } ?? Text(isRest ? "Other Topics" : "By Topic"), isHere: here != nil, opens: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
    }
}

/// The same in one menu, for a narrow room.
private struct PlaceMenu: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var study = model.study
        let topics = model.paperTopics, later = model.papersKept, missing = model.missingWorks.count
        Menu {
            Picker("Papers", selection: $study.place) {
                Text("All").tag(PaperWall.Place.all)
                if later > 0 { Text("For Later \(later)").tag(PaperWall.Place.later) }
                if missing > 0 { Text("You Lack \(missing)").tag(PaperWall.Place.missing) }
                Divider()
                ForEach(topics, id: \.name) { Text(verbatim: "\(Topic.displayName($0.name)) (\($0.count))").tag(PaperWall.Place.topic($0.name)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            StripLabel(text: here(later, missing), isHere: true, opens: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .padding(3)
        .floating()
        .fixedSize()
    }

    private func here(_ later: Int, _ missing: Int) -> Text {
        switch model.study.place {
        case .topic(let name): Text(verbatim: Topic.displayName(name))
        case .later: Text("For Later \(later)")
        case .missing: Text("You Lack \(missing)")
        case .all, .buildingOn: Text("All")
        }
    }
}

/// What is seldom needed.
private struct PaperTools: View {
    @Environment(LibraryModel.self) private var model
    @State private var isAskingAboutDoubtful = false

    var body: some View {
        @Bindable var study = model.study
        let doubtful = model.papers.doubtful.count
        Menu {
            if doubtful > 0 { Button("Paper or Book? \(doubtful) to Decide…") { isAskingAboutDoubtful = true } }
            Button("Copy These as BibTeX") { PaperPasteboard.copy(bibtex: model.papersOnWall, of: model) }
                .disabled(study.place == .missing)
            Divider()
            Toggle("Keep Papers off the Book Shelves", isOn: $study.keepsPapersApart)
        } label: {
            Label("More", systemImage: "ellipsis").labelStyle(.iconOnly).frame(height: 16)
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .roomButtons()
        .popover(isPresented: $isAskingAboutDoubtful, arrowEdge: .bottom) { DoubtfulPapers() }
    }
}

extension PaperWall.Order {
    var title: LocalizedStringKey {
        switch self {
        case .essential: "The Essential"
        case .newest: "The Newest"
        }
    }
}
