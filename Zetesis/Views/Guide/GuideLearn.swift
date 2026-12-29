import SwiftUI

struct GuideTopics: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            GuideTitle(title: "Books are gathered into topics",
                       text: "Zetesis proposes a topic for a book. You have the last word.")
            HStack(alignment: .top, spacing: 18) {
                example("Ornament", Brand.guideOrnament)
                example("Needlework", Brand.guideNeedlework)
                example("Lettering", Brand.guideLettering)
            }
            HStack(alignment: .top, spacing: 14) {
                GuideNote(icon: "sparkles", title: "By itself",
                          text: "Folders that hold several books become topics, and books alike go together. This mark says Zetesis chose.")
                GuideNote(icon: "hand.draw", title: "By hand",
                          text: "File a book in the drawer of its topic. What you set never changes by itself.")
                GuideNote(icon: "lightbulb", title: "Suggestions",
                          text: "Books it is not sure about wait there for your yes or no.")
            }
            .fixedSize(horizontal: false, vertical: true)
            Text("A topic is only a label: the files stay where they are.").foregroundStyle(.secondary)
        }
    }

    private func example(_ name: LocalizedStringKey, _ picture: NSImage) -> some View {
        VStack(spacing: 8) {
            Image(nsImage: picture).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true)
            Text(name).font(.headline)
        }
        .frame(maxWidth: .infinity)
    }
}

struct GuideFeatures: View {
    @Environment(LibraryModel.self) private var model
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GuideTitle(title: "What you can do", text: "A short tour, while your books are read.")
            if model.updater.isRunning {
                progress
            } else if let error = model.updater.lastError {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
            LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 14) {
                GuideNote(icon: "magnifyingglass", title: "Search",
                          text: "A word, an “exact phrase”, or geom* for every word that begins so.")
                GuideNote(icon: "sparkle.magnifyingglass", title: "By meaning",
                          text: "Describe what you look for, even in another language. Optional: see Settings.")
                GuideNote(icon: "book", title: "Read",
                          text: "A book opens at the page that matched, with the words highlighted.")
                GuideNote(icon: "books.vertical", title: "Shelves",
                          text: "Every cover and spine, as in a real library. Zoom in and out.")
                GuideNote(icon: "storefront", title: "Shop Window",
                          text: "The books that yours cite and you lack, and free ones to bring home.")
                GuideNote(icon: "square.and.arrow.up", title: "Export",
                          text: "Every passage a search found, in one Markdown file.")
            }
        }
    }

    private var progress: some View {
        let updater = model.updater, total = model.guide.total.readyCount
        return GuideCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(updater.phase == .idle ? String(localized: "Listing books…") : updater.phase.label).font(.headline)
                    Spacer()
                    if updater.phase == .text, total > 0 {
                        Text("\(min(updater.booksExtracted, total)) of \(total)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                if updater.phase == .text, total > 0 {
                    ProgressView(value: Double(min(updater.booksExtracted, total)), total: Double(total))
                } else {
                    ProgressView().progressViewStyle(.linear)
                }
                Text("You can close this guide: reading goes on, and the shelves fill when it is done.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

struct GuideNote: View {
    let icon: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.title2).foregroundStyle(GuideView.clay).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(RoomCard()))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
    }
}
