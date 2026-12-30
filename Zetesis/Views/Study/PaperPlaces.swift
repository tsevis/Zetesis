import SwiftUI

/// Beside the page: the courses, and under them the papers in other ways.
struct PaperPlaces: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                heading("Courses")
                ForEach(model.paperTopics, id: \.name) { topic in
                    let course = model.course(of: topic.name), lessons = course.lessons.count
                    PlaceRow(place: .topic(topic.name)) {
                        if lessons > 0 {
                            Text("\(model.lessonsRead(of: course)) of \(lessons)").help("Lessons you have read")
                        } else {
                            Text(topic.count, format: .number)
                        }
                    }
                }
                heading("Papers")
                ForEach(model.otherPlaces, id: \.self) { place in
                    PlaceRow(place: place) { Text(model.countOfPapers(at: place), format: .number) }
                }
            }
            .padding(.bottom, 8)
        }
        .scrollIndicators(.never)
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .padding(.leading, 9).padding(.top, 13).padding(.bottom, 3)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct PlaceRow<Count: View>: View {
    @Environment(LibraryModel.self) private var model
    let place: PaperList.Place
    @ViewBuilder let count: Count

    var body: some View {
        let isHere = model.studyPlace == place && model.study.find.isEmpty
        Button { model.showPapers(place) } label: {
            HStack(spacing: 6) {
                PaperPlaceTitle(place: place).lineLimit(1).truncationMode(.tail).fontWeight(isHere ? .semibold : .regular)
                Spacer(minLength: 4)
                count.monospacedDigit().foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 9)
            .frame(height: 27)
            .background { if isHere { RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.09)) } }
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
        Menu {
            Picker("Courses", selection: Binding { model.studyPlace } set: { model.showPapers($0) }) {
                ForEach(model.paperTopics.map { PaperList.Place.topic($0.name) } , id: \.self) { PaperPlaceTitle(place: $0).tag($0) }
                Divider()
                ForEach(model.otherPlaces, id: \.self) { PaperPlaceTitle(place: $0).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 5) {
                PaperPlaceTitle(place: model.studyPlace).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).accessibilityHidden(true)
            }
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 13).frame(height: 32)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .floating()
    }
}

struct PaperPlaceTitle: View {
    let place: PaperList.Place

    var body: some View {
        switch place {
        case .all: Text("All Papers")
        case .tray(let tray): Text(tray.title)
        case .topic(let name): Text(verbatim: Topic.displayName(name))
        case .unlabelled: Text("To Check")
        }
    }
}

extension LibraryModel {
    /// Every paper, those of each tray that holds any, and those that need a label.
    var otherPlaces: [PaperList.Place] {
        let trays = StudyRecord.Tray.allCases.map(PaperList.Place.tray)
        return [.all] + (trays + [.unlabelled]).filter { $0 == studyPlace || countOfPapers(at: $0) > 0 }
    }

    /// Among those to check are the items that may be no papers.
    func countOfPapers(at place: PaperList.Place) -> Int { countOfPapers(in: place) + (place == .unlabelled ? papers.doubtful.count : 0) }
}
