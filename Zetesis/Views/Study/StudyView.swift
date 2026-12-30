import SwiftUI

/// The room of the papers: every topic is a course, with what to read first and what comes next.
struct StudyView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var size = CGSize.zero

    /// A room narrower than this has the courses in a menu.
    private static let narrow = 680.0, places = 236.0, widest = 860.0, gap = 14.0

    var body: some View {
        Group {
            if model.papers.ids.isEmpty && model.papers.doubtful.isEmpty { empty.onBoard(colorScheme) } else { room }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { CourseBoard() }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .task(id: [model.shoots.isOnline, model.study.isReady]) { model.lookForShoots() }
    }

    private var room: some View {
        let isNarrow = size.width < Self.narrow
        return VStack(spacing: 0) {
            StudyStrip(isNarrow: isNarrow)
            HStack(alignment: .top, spacing: Self.gap) {
                if !isNarrow { PaperPlaces().frame(width: Self.places) }
                page
            }
            .padding(.horizontal, Self.gap)
            .padding(.bottom, CourseBoard.foot(in: size))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onBoard(colorScheme)
        }
    }

    @ViewBuilder
    private var page: some View {
        if case .topic(let topic) = model.studyPlace, model.study.find.isEmpty {
            CourseView(topic: topic).id(topic).padding(.leading, Self.gap)
        } else {
            PaperTable().frame(maxWidth: Self.widest).sheet().frame(maxWidth: .infinity)
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No Papers Yet", systemImage: "doc.richtext")
        } description: {
            Text(model.study.isReady
                ? "Zetesis found no papers among your books. You can say that one is a paper from its menu."
                : "Zetesis tells the papers from the books at its next update.")
        } actions: {
            if !model.study.isReady { Button("Update Now") { model.updater.run(now: true) }.disabled(model.updater.isRunning) }
        }
    }
}

private extension View {
    /// A sheet of paper that lies in the room.
    func sheet() -> some View {
        clipShape(RoundedRectangle(cornerRadius: 10))
            .background { RoundedRectangle(cornerRadius: 10).fill(RoomTrim()).shadow(color: .black.opacity(0.12), radius: 8, y: 3) }
    }
}
