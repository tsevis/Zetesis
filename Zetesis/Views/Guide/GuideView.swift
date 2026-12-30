import SwiftUI

/// First steps: choose the folders, see what is in them, and learn what Zetesis does while it reads them.
/// Shown at the first launch, and again from the Help menu.
struct GuideView: View {
    @Environment(LibraryModel.self) private var model

    static let width: CGFloat = 820

    var body: some View {
        let guide = model.guide
        VStack(spacing: 0) {
            Group {
                switch guide.step {
                case .welcome: GuideWelcome()
                case .folders: page { GuideFolders() }
                case .found: page { GuideFound() }
                case .topics: page { GuideTopics() }
                case .privacy: page { GuidePrivacy() }
                case .features: page { GuideFeatures() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Divider()
            footer(guide)
        }
        .background(RoomTrim())
        .tint(House.accent)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        let inside = content()
        return GeometryReader { window in
            ScrollView {
                inside
                    .frame(maxWidth: Self.width, alignment: .leading)
                    .padding(.horizontal, 40)
                    .padding(.vertical, 34)
                    // A short page stands in the middle of the window, a long one scrolls.
                    .frame(maxWidth: .infinity, minHeight: window.size.height)
            }
        }
    }

    private func footer(_ guide: GuideDesk) -> some View {
        ZStack {
            HStack(spacing: 8) {
                ForEach(GuideDesk.Step.allCases, id: \.self) { step in
                    Capsule().fill(step == guide.step ? House.accent : Color.secondary.opacity(0.3))
                        .frame(width: step == guide.step ? 22 : 8, height: 8)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: guide.step)
            .accessibilityElement()
            .accessibilityLabel("Step \(guide.step.rawValue + 1) of \(GuideDesk.Step.allCases.count)")
            HStack {
                if guide.step == .welcome {
                    Button("Not Now") { guide.isShown = false }
                } else {
                    Button("Back") { move(-1) }
                }
                Spacer()
                Button(nextLabel(guide.step), action: next)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canGoOn(guide))
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
    }

    private func nextLabel(_ step: GuideDesk.Step) -> LocalizedStringKey {
        switch step {
        case .welcome: "Get Started"
        case .found: model.library == nil ? "Build My Library" : "Continue"
        case .features: "To the Shelves"
        case .folders, .topics, .privacy: "Continue"
        }
    }

    private func canGoOn(_ guide: GuideDesk) -> Bool {
        switch guide.step {
        case .folders: !guide.folders.isEmpty
        case .found: !guide.isCounting && guide.total.readyCount > 0
        case .welcome, .topics, .privacy, .features: true
        }
    }

    private func next() {
        switch model.guide.step {
        case .found:
            model.buildFromGuide()
            move(1)
        case .features:
            model.guide.isShown = false
        case .welcome, .folders, .topics, .privacy: move(1)
        }
    }

    private func move(_ by: Int) {
        if let step = GuideDesk.Step(rawValue: model.guide.step.rawValue + by) { model.guide.step = step }
    }
}

/// A page's heading and the sentence under it.
struct GuideTitle: View {
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 28, weight: .semibold, design: .serif))
            Text(text).font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 20)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The box most things of the guide stand in.
struct GuideCard<Content: View>: View {
    var isMarked = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10)
                .fill(isMarked ? AnyShapeStyle(House.accent.opacity(0.10)) : AnyShapeStyle(RoomCard())))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isMarked ? House.accent.opacity(0.45) : Color.primary.opacity(0.08)))
    }
}

/// An icon, a line in bold and one under it, with something to press at the end.
struct GuideRow<Trailing: View>: View {
    let icon: String
    let title: Text
    let text: Text
    var isMarked = false
    @ViewBuilder let trailing: Trailing

    var body: some View {
        GuideCard(isMarked: isMarked) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundStyle(House.accent).frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.headline)
                    text.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                trailing
            }
        }
    }
}
