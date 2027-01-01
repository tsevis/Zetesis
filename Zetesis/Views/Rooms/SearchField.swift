import SwiftUI

/// AnaZetesis, the circle of the options and the search field, side by side at the end of the toolbar. The system's own field
/// takes a place of its own there and leaves the circle behind, farther the wider the window is.
struct SearchCorner: ToolbarContent {
    var body: some ToolbarContent {
        if #available(macOS 26, *) {
            // Each has its own glass.
            ToolbarItem(placement: .primaryAction) { SiblingButton() }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) { MoreMenu() }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) { SearchField() }
        } else {
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 6) {
                    SiblingButton().labelStyle(.iconOnly).fixedSize()
                    MoreMenu().fixedSize()
                    SearchField().background(.primary.opacity(0.06), in: Capsule())
                }
            }
        }
    }
}

/// Searches the whole library, from every room.
struct SearchField: View {
    @Environment(LibraryModel.self) private var model
    @FocusState private var isFocused: Bool

    /// The toolbar does not follow a field that changes its width.
    private static let width = 236.0, height = 28.0

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search", text: $model.searchText,
                      prompt: Text(model.isSearchingByMeaning ? "Describe what you are looking for" : "Search the whole library"))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isFocused)
                .onExitCommand(perform: leave)
            if !model.searchText.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { model.searchText = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: Self.width, height: Self.height)
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
        .onChange(of: model.isSearchCalled, initial: true) { _, isCalled in
            guard isCalled else { return }
            model.isSearchCalled = false
            // A field that has just come on screen cannot take them yet.
            Task { isFocused = true }
        }
    }

    /// Esc empties the field; in an empty one it gives the keys back to the room.
    private func leave() {
        if model.searchText.isEmpty { isFocused = false } else { model.searchText = "" }
    }
}
