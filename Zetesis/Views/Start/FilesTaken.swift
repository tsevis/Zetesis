import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// Files dropped here from the Finder go to the shelf of the topic that is shown.
    func takesFiles() -> some View { modifier(FilesTaken()) }
}

private struct FilesTaken: ViewModifier {
    @Environment(LibraryModel.self) private var model
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        @Bindable var finder = model.starts.finder
        let topic = model.topicForFiles
        content
            // By their kind: a book dragged over its own shelf on its way to another topic is not for here.
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                guard let topic else { return false }
                Task {
                    var files: [URL] = []
                    for provider in providers {
                        if let file = await address(of: provider) { files.append(file) }
                    }
                    _ = model.takeIn(files, for: topic)
                }
                return true
            }
            .overlay {
                if isTargeted, let topic {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(House.accent, lineWidth: 3).padding(4)
                        .overlay(alignment: .top) {
                            Text("Put on the shelf “\(Topic.displayName(topic))”").font(.callout.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .background(.regularMaterial, in: .capsule).padding(.top, 18)
                        }
                        .allowsHitTesting(false)
                }
            }
            .sheet(isPresented: $finder.isAsked) {
                if let topic = finder.topic {
                    LibraryFinder(topic: topic, put: { put($0, $1, on: topic) }, point: point, close: { finder.clear() })
                }
            }
    }

    private func address(of provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { done in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url) }
        }
    }

    private func put(_ books: [Book], _ files: [URL], on topic: String) {
        model.starts.finder.clear()
        model.file(books, on: topic)
        model.bringIn(files, for: topic)
    }

    private func point() {
        Task {
            let picked = await FolderPicker.chooseBooks()
            if !picked.isEmpty { model.lookInside(picked) }
        }
    }
}

/// Over the shelf of a topic that is not being begun: how many of the files dropped on it are still being read.
struct NewcomersNote: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        if model.startingTopic == nil, let topic = model.topicForFiles, let coming = model.starts.coming[topic]?.count, coming > 0 {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("New books being read for this shelf: \(coming)")
                Spacer()
            }
            .font(.callout)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoomTrim())
            .overlay(alignment: .bottom) { Divider() }
        }
    }
}
