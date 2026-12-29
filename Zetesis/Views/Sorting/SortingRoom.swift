import SwiftUI

/// The room where the person has the last word: which topic a book goes under, which copy to keep,
/// and which files must become PDF before they can be read.
struct SortingRoom: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let place = model.place(in: .sorting)
        Group {
            switch place {
            case .duplicates: DuplicateRack().overlay(alignment: .top) { strip(place) }
            case .formats: OtherFormats().safeAreaInset(edge: .top, spacing: 0) { strip(place) }.withFoot()
            default: SortingTable().safeAreaInset(edge: .top, spacing: 0) { strip(place) }.withFoot()
            }
        }
        .background { RoomWall() }
        .task(id: model.booksRevision) {
            if let library = model.library { await model.reportDesk.findOtherFormats(library: library) }
        }
    }

    private func strip(_ place: Shelf) -> some View {
        RoomStrip(places: places(place), place: Binding { place } set: { model.go(to: $0) }) {
            if place == .duplicates { HiddenFindingsButton() }
        }
    }

    private func places(_ place: Shelf) -> [RoomPlace<Shelf>] {
        let formats = model.reportDesk.toConvert.convertible.count
        return [RoomPlace(model.desk.hasLooked ? "Topics · \(model.suggestionCount)" : "Topics", .suggestions), RoomPlace("Copies · \(model.twins.groups.count)", .duplicates)]
            + (place == .formats || formats > 0 ? [RoomPlace("Other Formats · \(formats)", .formats)] : [])
    }
}

/// Findings the person said no to can be seen again.
struct HiddenFindingsButton: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let hidden = model.reportDesk.hidden.count
        if hidden > 0 {
            Text("Hidden: \(hidden)").foregroundStyle(.secondary)
            Button("Show Again") { model.showHiddenFindings() }.buttonStyle(.houseLink)
        }
    }
}

/// Files that cannot be searched until they are PDF.
private struct OtherFormats: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let survey = model.reportDesk.toConvert
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(survey.convertible.count) books in other formats").font(.system(size: 26, weight: .semibold, design: .serif))
                    Text(ConvertCard.explanation(survey.convertibleFormats)).foregroundStyle(.secondary).frame(maxWidth: 620, alignment: .leading)
                    ConvertButton(books: survey.convertible).padding(.top, 4)
                }
                LazyVGrid(columns: IndexCard.columns, spacing: IndexCard.gap) {
                    ForEach(survey.convertible, id: \.self) { file in
                        IndexCard(title: file.deletingPathExtension().lastPathComponent, byline: file.deletingLastPathComponent().lastPathComponent,
                                  mark: file.pathExtension.uppercased())
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 1180)
            .frame(maxWidth: .infinity)
        }
    }
}
