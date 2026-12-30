import SwiftUI

/// At the foot of the shop window and of the list of what is missing: what Zetesis is doing now, and what came of it.
struct WindowNotices: View {
    @Environment(LibraryModel.self) private var model
    /// Said when there is nothing to show and nothing on its way.
    var emptyText: LocalizedStringKey?

    var body: some View {
        let window = model.window
        VStack(spacing: 8) {
            if let learned = window.learned { LearnedNotice(learned: learned).notice() }
            if let emptyText, !window.isLooking { Text(emptyText).notice() }
            if let progress = window.progress { WindowPatience(progress: progress).transition(.opacity) }
            if let seeking = window.seeking {
                Patience(title: "Looking for free copies…", detail: Text("Found so far: \(window.freeCopies.count)"), done: seeking).transition(.opacity)
            }
            ForEach(window.downloaded) { DownloadNotice(book: $0).transition(.opacity) }
            if let trouble = window.trouble { Label(trouble, systemImage: "wifi.exclamationmark").font(.callout).notice() }
        }
        .padding(14)
        .animation(.smooth(duration: 0.22), value: window.isLooking)
        .animation(.smooth(duration: 0.22), value: window.seeking == nil)
    }
}

/// More books are on their way: how far the search for them is, so that nobody leaves the window too early.
private struct WindowPatience: View {
    let progress: WindowProgress

    var body: some View {
        Patience(title: "More books are on their way…", detail: detail, done: progress.done)
    }

    private var detail: Text {
        switch progress.step {
        case .asking where progress.proposed == 0: Text("Open Library and the Internet Archive are asked")
        case .asking: Text("Open Library and the Internet Archive proposed \(progress.proposed) so far")
        case .checking: Text("Looking for the \(progress.proposed) proposed in the pages of your books")
        case .choosing: Text("Keeping those that belong to the topic")
        }
    }
}

private struct Patience: View {
    let title: LocalizedStringKey
    let detail: Text
    let done: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(title).font(.headline)
            }
            ProgressView(value: min(max(done, 0), 1)).progressViewStyle(.linear).animation(.smooth, value: done)
            detail.font(.callout).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(width: 420)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

/// A free book that is being brought, or has come. What came of it fades away by itself, unless the pointer is on it.
private struct DownloadNotice: View {
    @Environment(LibraryModel.self) private var model
    let book: WindowBook
    @State private var isPointed = false

    private struct Wait: Equatable { let download: WindowDesk.Download?, isPointed: Bool }
    /// A trouble takes longer to read.
    private static let read = Duration.seconds(5), troubleRead = Duration.seconds(10), fade = 1.5

    var body: some View {
        let window = model.window
        HStack(spacing: 12) {
            switch window.downloads[book.id] {
            case .running(let part):
                ProgressView(value: part).progressViewStyle(.circular).controlSize(.small)
                name
                if let part { Text(part, format: .percent.precision(.fractionLength(0))).monospacedDigit().foregroundStyle(.secondary) }
                Button("Stop") { window.stopDownload(book) }.controlSize(.small)
            case .done(let file):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                name
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }.controlSize(.small)
                close
            case .failed(let why):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    name
                    Text(why).font(.callout).foregroundStyle(.secondary)
                }
                close
            case nil: EmptyView()
            }
        }
        .notice(isShown: window.downloads[book.id] != nil)
        .onHover { isPointed = $0 }
        .task(id: Wait(download: window.downloads[book.id], isPointed: isPointed)) { await passAway() }
    }

    private func passAway() async {
        guard !isPointed, let download = model.window.downloads[book.id], !download.isRunning else { return }
        let hasFailed = if case .failed = download { true } else { false }
        try? await Task.sleep(for: hasFailed ? Self.troubleRead : Self.read)
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: Self.fade)) { model.window.passOver(book) }
    }

    private var name: some View { Text(verbatim: book.mainTitle).fontWeight(.medium).lineLimit(1).frame(maxWidth: 320).fixedSize(horizontal: false, vertical: true) }

    private var close: some View {
        Button("Close", systemImage: "xmark") { model.window.forgetDownload(book) }.labelStyle(.iconOnly).buttonStyle(.plain)
    }
}

extension View {
    /// A line at the foot of the window.
    @ViewBuilder
    func notice(isShown: Bool = true) -> some View {
        if isShown { padding(.horizontal, 14).padding(.vertical, 8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) }
    }
}
