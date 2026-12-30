import SwiftUI

/// Asks before anything goes out to the internet.
struct InternetInvitation<Buttons: View>: View {
    let title: LocalizedStringKey, text: LocalizedStringKey
    @ViewBuilder let buttons: Buttons

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "globe").font(.title2).foregroundStyle(House.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            buttons
        }
        .padding(14)
        .frame(maxWidth: 680)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.top, 14)
    }
}
