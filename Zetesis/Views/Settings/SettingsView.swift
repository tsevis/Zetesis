import SwiftUI

/// Settings, in the main window: old books along the top, the pages at the left, one page at a time.
struct SettingsView: View {
    @Environment(LibraryModel.self) private var model
    let page: SettingsPage

    private static let bannerHeight: CGFloat = 132

    var body: some View {
        VStack(spacing: 0) {
            banner
            HStack(alignment: .top, spacing: 0) {
                pages
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        switch page {
                        case .library: LibrarySettings()
                        case .updates: UpdateSettings()
                        case .meaning: MeaningSettings()
                        case .language: LanguageSettings()
                        case .help: HelpSettings()
                        }
                    }
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(32)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(GuideView.clay)
        .navigationTitle("Settings")
        .onExitCommand { model.settingsPage = nil }
    }

    private var banner: some View {
        Color.clear
            .frame(height: Self.bannerHeight)
            .overlay(alignment: .bottom) { Image(nsImage: Brand.guideArt).resizable().scaledToFill() }
            .clipped()
            .accessibilityHidden(true)
    }

    private var pages: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Settings").font(.system(size: 24, weight: .semibold, design: .serif)).padding(.bottom, 12)
            ForEach(SettingsPage.allCases, id: \.self) { item in
                Button { model.settingsPage = item } label: { PageLabel(page: item, isChosen: item == page) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(item == page ? .isSelected : [])
            }
            Spacer()
            Button { model.settingsPage = nil } label: {
                Label("Back to the Books", systemImage: "books.vertical").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(20)
        .frame(width: 236, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(.background.secondary)
    }
}

private struct PageLabel: View {
    let page: SettingsPage
    let isChosen: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .frame(width: 30, height: 30)
                .foregroundStyle(isChosen ? .white : GuideView.clay)
                .background(RoundedRectangle(cornerRadius: 7).fill(isChosen ? GuideView.clay : GuideView.clay.opacity(0.12)))
            Text(title).fontWeight(isChosen ? .semibold : .regular)
            Spacer(minLength: 0)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(isChosen ? GuideView.clay.opacity(0.12) : .clear))
        .contentShape(Rectangle())
    }

    private var icon: String {
        switch page {
        case .library: "books.vertical.fill"
        case .updates: "arrow.triangle.2.circlepath"
        case .meaning: "sparkle.magnifyingglass"
        case .language: "globe"
        case .help: "questionmark"
        }
    }

    private var title: LocalizedStringKey {
        switch page {
        case .library: "Library"
        case .updates: "Updates"
        case .meaning: "Search by Meaning"
        case .language: "Language"
        case .help: "Help"
        }
    }
}

/// A choice that is on or off.
struct SettingsSwitch: View {
    let icon: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        GuideRow(icon: icon, title: Text(title), text: Text(text)) {
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden()
        }
    }
}

/// Something to do.
struct SettingsAction: View {
    let icon: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    let button: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        GuideRow(icon: icon, title: Text(title), text: Text(text)) { Button(button, action: action).fixedSize() }
    }
}
