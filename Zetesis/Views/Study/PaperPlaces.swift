import SwiftUI

/// Beside the list: the papers of a topic, those one reads, and those that need a label.
struct PaperPlaces: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                PlaceRow(place: .all, title: Text("All Papers"))
                heading("Reading Progress")
                PlaceRow(place: .unread, title: Text("Unread"))
                ForEach(StudyRecord.Tray.allCases) { PlaceRow(place: .tray($0), title: Text($0.title)) }
                if model.papersToLabel > 0 {
                    heading("Without a Label")
                    PlaceRow(place: .unlabelled, title: Text("To Check"), count: model.papersToLabel)
                }
                heading("Topics")
                ForEach(model.paperTopics, id: \.name) {
                    PlaceRow(place: .topic($0.name), title: Text(verbatim: Topic.displayName($0.name)), count: $0.count)
                }
            }
            .padding(8)
        }
        .scrollIndicators(.never)
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .padding(.leading, 9).padding(.top, 13).padding(.bottom, 3)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct PlaceRow: View {
    @Environment(LibraryModel.self) private var model
    let place: PaperList.Place
    let title: Text
    /// Nil: it is counted here.
    var count: Int?

    var body: some View {
        let isHere = model.study.place == place
        Button { model.study.place = place } label: {
            HStack(spacing: 6) {
                title.lineLimit(1).truncationMode(.tail).fontWeight(isHere ? .semibold : .regular)
                Spacer(minLength: 4)
                Text(count ?? model.countOfPapers(in: place), format: .number).monospacedDigit().foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 9)
            .frame(height: 27)
            .background { if isHere { RoundedRectangle(cornerRadius: 6).fill(Plant.leaf.opacity(0.24)) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isHere ? .isSelected : [])
    }
}

/// The same in a menu, for a narrow room.
struct PaperPlacesMenu: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var study = model.study
        Menu {
            Picker("Papers", selection: $study.place) {
                Text("All Papers").tag(PaperList.Place.all)
                Text("Unread").tag(PaperList.Place.unread)
                ForEach(StudyRecord.Tray.allCases) { Text($0.title).tag(PaperList.Place.tray($0)) }
                if model.papersToLabel > 0 { Text("To Check").tag(PaperList.Place.unlabelled) }
                Divider()
                ForEach(model.paperTopics, id: \.name) { Text(verbatim: Topic.displayName($0.name)).tag(PaperList.Place.topic($0.name)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            PaperPlaceTitle()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
    }
}

/// The name of the place whose papers are in the list.
struct PaperPlaceTitle: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        title.font(.system(size: 19, weight: .medium, design: .serif)).lineLimit(1)
    }

    private var title: Text {
        switch model.study.place {
        case .all: Text("All Papers")
        case .unread: Text("Unread")
        case .tray(let tray): Text(tray.title)
        case .topic(let name): Text(verbatim: Topic.displayName(name))
        case .unlabelled: Text("To Check")
        case .buildingOn(let id): Text("Your papers that build on “\(model.booksByID[id].map(model.paperTitle) ?? "")”.")
        }
    }
}

extension LibraryModel {
    /// Papers without authors or a year, and items that may be no papers.
    var papersToLabel: Int { countOfPapers(in: .unlabelled) + papers.doubtful.count }
}
