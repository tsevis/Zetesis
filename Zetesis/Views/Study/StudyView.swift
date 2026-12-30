import SwiftUI

/// The room of the papers, a greenhouse: what grew from a paper is its shoots, and what it rests on is its roots.
struct StudyView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        if model.papers.ids.isEmpty && model.papers.doubtful.isEmpty {
            empty.background { Greenhouse(part: .bench) }
        } else {
            switch model.study.bench {
            case .mine:
                VStack(spacing: 0) {
                    StudyStrip()
                    PaperTable()
                }
                .background { Greenhouse(part: .bench) }
            case .shoots: NewShootsView().overlay(alignment: .top) { StudyStrip() }
            case .roots: MissingRootsView().overlay(alignment: .top) { StudyStrip() }
            }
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
