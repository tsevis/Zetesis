import SwiftUI

/// The quiet line under every room: the studio's mark, what the room has to say, and how the index is.
struct FootBar<Content: View>: View {
    @ViewBuilder let content: Content

    static var height: Double { 38 }

    var body: some View {
        HStack(spacing: 12) {
            TsevisMark()
            content
            IndexButton()
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .frame(height: Self.height)
        .background(RoomTrim())
        .overlay(alignment: .top) { Divider() }
    }
}

extension View {
    /// Under a room that has nothing of its own to say there.
    func withFoot() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { FootBar { Spacer(minLength: 0) } }
    }
}

/// How the index is, in a few words; a click tells the rest. It asks to be seen only when something is wrong.
private struct IndexButton: View {
    @Environment(LibraryModel.self) private var model
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: { label }
            .buttonStyle(.plain)
            .fixedSize()
            .help("The index of your books")
            .popover(isPresented: $isOpen, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 12) {
                    IndexStatus()
                    HStack {
                        Button("Settings…") {
                            isOpen = false
                            model.settingsPage = .library
                        }
                        Spacer()
                        Button("Update Now") { model.updater.run(now: true) }.disabled(model.updater.isRunning)
                    }
                    .controlSize(.small)
                }
                .padding(16)
                .frame(width: 300)
            }
    }

    @ViewBuilder
    private var label: some View {
        if model.isIndexInTrouble {
            Label("Needs a look", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        } else if model.updater.isRunning {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text(model.updater.phase.label).foregroundStyle(.secondary)
            }
        } else if let updated = model.lastUpdated {
            Text("Index: \(updated.formatted(.relative(presentation: .named)))").foregroundStyle(.tertiary)
        }
    }
}

extension LibraryModel {
    /// Something of the index asks for the person: the disk, a tool, or an error.
    fileprivate var isIndexInTrouble: Bool {
        !libraryIsReachable || updater.greekBooksWaiting > 0 || updater.lastError != nil || errorMessage != nil
    }
}
