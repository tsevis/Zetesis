import AppKit
import SwiftUI

/// Over the window: how many free books were downloaded, and which.
struct BroughtButton: View {
    @Environment(LibraryModel.self) private var model
    /// The free books of the topic that were not.
    var left: Int?
    @State private var isShown = false

    var body: some View {
        let brought = model.window.brought
        if !brought.isEmpty {
            Button { isShown = true } label: { Label("Downloaded: \(brought.count)", systemImage: "arrow.down.circle").monospacedDigit() }
                .help("The free books you have downloaded, and where they are")
                .popover(isPresented: $isShown, arrowEdge: .bottom) { BroughtList(left: left) }
        }
    }
}

/// The free books that were downloaded, the latest first.
private struct BroughtList: View {
    @Environment(LibraryModel.self) private var model
    let left: Int?
    /// Those whose file is not where it was put; asked aside, since a disk may be slow to answer.
    @State private var gone: Set<String> = []

    var body: some View {
        let brought = model.window.brought
        VStack(alignment: .leading, spacing: 10) {
            Text("Downloaded: \(brought.count)").font(.headline)
            if let left { Text("Free books left for this topic: \(left)").foregroundStyle(.secondary) }
            Divider()
            ScrollView { VStack(alignment: .leading, spacing: 9) { ForEach(brought.reversed(), content: row) } }.frame(maxHeight: 320)
        }
        .monospacedDigit()
        .padding(16)
        .frame(width: 400)
        .task(id: brought) {
            gone = await Task.detached { Set(brought.filter { !FileManager.default.fileExists(atPath: $0.path) }.map(\.id)) }.value
        }
    }

    private func row(_ one: BroughtBook) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: one.book.mainTitle).lineLimit(1)
                Group { if gone.contains(one.id) { Text("The file is no longer where you put it") } else { Text(verbatim: one.book.byline) } }
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .help(Text(verbatim: "\(one.book.title)\n\(one.path)"))
            Spacer(minLength: 8)
            if !gone.contains(one.id) {
                Button("Show in Finder", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([one.file]) }.help("Show in Finder")
            }
            Button("Put Back in the Cart", systemImage: "arrow.uturn.backward") { model.window.putBack(one) }
                .help("Put Back in the Cart")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
    }
}
