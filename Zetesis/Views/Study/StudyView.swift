import SwiftUI

/// The room of the papers: all of them on the shelves of a wall, their first pages to the reader, as a reading room
/// shows its journals.
struct StudyView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        Group {
            if model.papers.ids.isEmpty { empty } else {
                ZStack(alignment: .top) {
                    if model.study.place == .missing { MissingPapers() } else { PaperRack() }
                    PaperStrip()
                }
            }
        }
        .background { RoomWall() }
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
