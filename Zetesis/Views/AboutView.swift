import SwiftUI

/// The splash screen: shown over the window at every launch and again from
/// About Zetesis, as in biblioteca, Nino and Philon.
struct AboutView: View {
    /// While Zetesis opens, there is only its picture and its name: it goes by itself once the books are here.
    let isOpening: Bool
    let close: () -> Void
    @Environment(\.openURL) private var openURL

    private static let artHeight: CGFloat = 310

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: Brand.splashArt)
                .resizable()
                .scaledToFill()
                .frame(height: Self.artHeight)
                .clipped()
                .accessibilityHidden(true)
            title
            if !isOpening {
                Text(verbatim: Self.about)
                    .font(.system(size: 12.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 30)
                    .padding(.bottom, 18)
                footer
            }
        }
        .frame(width: 760)
        .background(RoomTrim())
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            // The name as its Greek letters: the same in every language.
            Text(verbatim: "ΖΗΤΗΣΙΣ")
                .font(.system(size: 36, weight: .bold, design: .serif))
                .tracking(2)
                .foregroundStyle(House.accent)
                .accessibilityLabel(Text(Brand.name))
            Text(Brand.tagline).font(.system(size: 14)).foregroundStyle(.secondary)
            Spacer()
            Text(Brand.version).font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).fixedSize()
        }
        .padding(.horizontal, 30)
        .padding(.top, 20)
        .padding(.bottom, isOpening ? 22 : 12)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 14) {
                Image(nsImage: Brand.logo).resizable().scaledToFit().frame(height: 20).accessibilityHidden(true)
                Text("Created by Charis Tsevis, with the help of Claude Code.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                link("tsevis.com", Brand.website)
                link("github.com/tsevis", Brand.github)
                Spacer()
                Button("Continue", action: close)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 14)
        }
        .background(RoomTrim())
        .tint(House.accent)
    }

    private func link(_ label: String, _ url: URL?) -> some View {
        Button(label) { if let url { openURL(url) } }
            .buttonStyle(.houseLink)
            .font(.system(size: 11))
    }

    private static var about: String {
        String(localized: """
            Type a word and Zetesis finds it on every page of every book in your library: PDF, EPUB, \
            DjVu, Word, plain text and Markdown. Scanned books too, read with the Mac's own text \
            recognition, and Greek ones with Tesseract. The reader opens at the page that matched, \
            with the words highlighted.

            Nothing leaves this Mac, unless you let the shop window ask the internet. Your books are never moved, and nothing is written in them but \
            the notes you make; the index is kept apart \
            from them and follows the library as it grows.
            """)
    }
}

/// Blurs and disables the window's content while the splash screen is open.
struct AboutPresentation<Content: View>: View {
    let isPresented: Bool
    var isOpening = false
    let dismiss: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            content
                .blur(radius: isPresented ? 8 : 0)
                .disabled(isPresented)
                .accessibilityHidden(isPresented)
            if isPresented {
                AboutOverlay(isOpening: isOpening, dismiss: dismiss)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.16), value: isPresented)
    }
}

private struct AboutOverlay: View {
    let isOpening: Bool
    let dismiss: () -> Void
    @FocusState private var hasKeyboardFocus: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
            AboutView(isOpening: isOpening, close: dismiss)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.22), radius: 30, y: 10)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($hasKeyboardFocus)
        .onAppear { hasKeyboardFocus = true }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        // A containing element: a label set on the overlay itself would replace
        // the names of the links and the Continue button inside it.
        .accessibilityElement(children: .contain)
        .accessibilityLabel("About Zetesis")
        .accessibilityAddTraits(.isModal)
    }
}
