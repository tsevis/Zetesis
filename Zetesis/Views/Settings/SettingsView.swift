import SwiftUI

/// Settings, in the main window: the card catalogue of a library, with a drawer for every page. The one that is
/// pulled out has its card beside it.
struct SettingsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let page: SettingsPage

    private static let margin = 28.0, headHeight = 64.0
    /// The cabinet as large as the window has room for, in points to a metre.
    private static let scales = 330.0...440.0, share = 0.36
    /// How far the feet stand into the floor.
    private static let onFloor = 54.0

    var body: some View {
        GeometryReader { area in
            let scale = min(max(area.size.width * Self.share, Self.scales.lowerBound), Self.scales.upperBound,
                            (area.size.height - Self.headHeight - Self.onFloor) / Catalogue.size.height)
            VStack(spacing: 0) {
                head.frame(height: Self.headHeight)
                HStack(alignment: .bottom, spacing: 0) {
                    Catalogue(page: page, scale: scale) { model.settingsPage = $0 }
                        .padding(.bottom, Self.onFloor)
                    card.padding(.bottom, Self.margin)
                }
                .padding(.trailing, Self.margin)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .background {
            ZStack(alignment: .bottom) {
                RoomWall()
                RoomFloor()
            }
        }
        .tint(House.accent)
        .navigationTitle("Settings")
        .onExitCommand { model.settingsPage = nil }
        .animation(reducesMotion ? nil : .smooth(duration: 0.26), value: page)
    }

    private var head: some View {
        HStack {
            Text("Settings").font(.system(size: 28, weight: .semibold, design: .serif))
            Spacer()
            Button("Back to the Books", systemImage: "books.vertical") { model.settingsPage = nil }
                .roomButtons()
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, Self.margin)
    }

    /// Comes out of the cabinet, and goes back into it.
    private var card: some View {
        SettingsCard(title: page.title, number: (SettingsPage.allCases.firstIndex(of: page) ?? 0) + 1) {
            switch page {
            case .library: LibrarySettings()
            case .look: LookSettings()
            case .updates: UpdateSettings()
            case .meaning: MeaningSettings()
            case .language:
                LanguageSettings()
                VoiceSettings()
            case .help: HelpSettings()
            }
        }
        .id(page)
        .transition(reducesMotion ? .opacity : .asymmetric(
            insertion: .offset(x: -90, y: 26).combined(with: .scale(scale: 0.94, anchor: .leading)).combined(with: .opacity),
            removal: .opacity))
    }
}

/// A card of the catalogue, as large as a page: its heading over a red line, and the hole for the drawer's rod.
private struct SettingsCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: LocalizedStringKey
    let number: Int
    @ViewBuilder let content: Content

    private var widest: Double { 760 }
    private var hole: Double { 17 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 13, weight: .semibold, design: .serif))
                Spacer()
                Text(number, format: .number).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(House.accent)
            }
            .padding(.horizontal, 28)
            .frame(height: 40)
            House.accent.opacity(0.55).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { content }
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            rod
        }
        .frame(maxWidth: widest, maxHeight: .infinity)
        .background(face)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.black.opacity(0.1), lineWidth: 0.5) }
        .compositingGroup()
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.24), radius: 18, y: 10)
        .frame(maxWidth: .infinity)
    }

    private var rod: some View {
        Circle().fill(.black.opacity(colorScheme == .dark ? 0.5 : 0.2)).frame(width: hole, height: hole)
            .overlay { Circle().strokeBorder(.white.opacity(colorScheme == .dark ? 0.12 : 0.7), lineWidth: 1) }
            .frame(height: 38)
            .accessibilityHidden(true)
    }

    private var face: some ShapeStyle {
        colorScheme == .dark ? AnyShapeStyle(Color(.sRGB, red: 0.142, green: 0.144, blue: 0.150))
            : AnyShapeStyle(LinearGradient(colors: Paper.sheet, startPoint: .top, endPoint: .bottom))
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
