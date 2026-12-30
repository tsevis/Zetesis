import SwiftUI

/// At the top of the room of the papers: finding one, and what is seldom needed. In a narrow room the courses too.
struct StudyStrip: View {
    @Environment(LibraryModel.self) private var model
    let isNarrow: Bool

    var body: some View {
        @Bindable var study = model.study
        HStack(spacing: 10) {
            if isNarrow { PaperPlacesMenu() }
            Spacer(minLength: 0)
            FindField(text: $study.find)
            PaperTools()
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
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

/// What is seldom needed.
private struct PaperTools: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var study = model.study
        @Bindable var shoots = model.shoots
        Menu {
            if shoots.isOnline {
                Button("Look for New Papers Again") { model.lookForShoots(anew: true) }.disabled(shoots.progress != nil)
                Toggle("Ask OpenAlex", isOn: $shoots.isOnline)
                Divider()
            }
            Button("Copy These as BibTeX") { PaperPasteboard.copy(bibtex: model.listedPapers, of: model) }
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
