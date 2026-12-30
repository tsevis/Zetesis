import SwiftUI

/// Beside the globe: its countries, or the languages or the authors to look for on it.
struct GlobeList: View {
    @Environment(LibraryModel.self) private var model
    let onCountry: (String) -> Void
    /// The books that are looked for have changed.
    let onShow: () -> Void
    private static let row = 26.0, rowsHeight = 416.0

    var body: some View {
        @Bindable var globe = model.globe
        let found = found
        VStack(alignment: .leading, spacing: 0) {
            if globe.tab == .authors {
                TextField("Find an Author", text: $globe.find).textFieldStyle(.roundedBorder).padding(.horizontal, 10).padding(.bottom, 8)
            }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(found) { row($0) } }.padding(.horizontal, 6)
                }
                .frame(height: min(Double(found.count) * Self.row, Self.rowsHeight))
                .onChange(of: globe.country) { if globe.tab == .countries, let code = globe.country { reader.scrollTo(code) } }
            }
            if found.isEmpty, !globe.find.isEmpty { Text("No author of that name").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12) }
            foot
        }
        .padding(.vertical, 10)
        .floating(in: RoundedRectangle(cornerRadius: 16))
    }

    private var found: [GlobeAtlas.Entry] {
        let globe = model.globe, all = globe.atlas.entries(globe.tab), words = globe.find.split(separator: " ")
        guard globe.tab == .authors, !words.isEmpty else { return all }
        return all.filter { entry in words.allSatisfy { entry.name.localizedStandardContains($0) } }
    }

    private var chosen: String? {
        switch model.globe.tab {
        case .countries: model.globe.country
        case .languages: model.globe.language
        case .authors: model.globe.author
        }
    }

    private func row(_ entry: GlobeAtlas.Entry) -> some View {
        let isChosen = entry.id == chosen
        return Button { choose(entry.id, isChosen: isChosen) } label: {
            HStack(spacing: 6) {
                Text(entry.name).lineLimit(1).fontWeight(isChosen ? .semibold : .regular)
                Spacer(minLength: 4)
                Text(entry.books.count.formatted()).monospacedDigit().opacity(0.6)
            }
            .font(.callout)
            .foregroundStyle(isChosen ? Color.white : .primary)
            .padding(.horizontal, 8)
            .frame(height: Self.row)
            .background(isChosen ? House.accent : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// A second click on a language or an author lets all the books show again.
    private func choose(_ id: String, isChosen: Bool) {
        let globe = model.globe, next = isChosen ? nil : id
        switch globe.tab {
        case .countries: return onCountry(id)
        case .languages: globe.language = next
        case .authors: globe.author = next
        }
        model.selectedBookIDs = []
        onShow()
    }

    private var shelf: Shelf? {
        guard let chosen else { return nil }
        return switch model.globe.tab {
        case .countries: .country(chosen)
        case .languages: .language(chosen)
        case .authors: .author(chosen)
        }
    }

    private var foot: some View {
        VStack(alignment: .leading, spacing: 5) {
            Divider().padding(.bottom, 3)
            if let shelf { Button("Show on the Shelves") { model.go(to: shelf) }.buttonStyle(HouseLink()) }
            if let progress = model.countries.progress {
                Text("Looking for the country: \(progress.done) of \(progress.total) books").foregroundStyle(.secondary)
            } else if model.globe.atlas.lost > 0 {
                Button("\(model.globe.atlas.lost) books do not say where") { model.go(to: .country("")) }
                    .buttonStyle(HouseLink())
                    .help("Their pages do not tell in which country they were published, so they are not on the globe")
            }
        }
        .font(.caption)
        .padding(.horizontal, 12).padding(.top, 6)
    }
}
