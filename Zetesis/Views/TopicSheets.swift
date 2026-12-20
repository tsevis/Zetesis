import SwiftUI

/// What the sidebar is asked to do with a topic, each shown before it happens.
enum TopicTask: Identifiable {
    case rename(String)
    case merge(String, into: String)
    case dissolve(String)

    var id: String {
        switch self {
        case .rename(let name): "rename|\(name)"
        case .merge(let name, let other): "merge|\(name)|\(other)"
        case .dissolve(let name): "dissolve|\(name)"
        }
    }
}

struct TopicSheet: View {
    let task: TopicTask

    var body: some View {
        Group {
            switch task {
            case .rename(let name): RenameTopic(name: name)
            case .merge(let name, let other): MergeTopic(name: name, other: other)
            case .dissolve(let name): DissolveTopic(name: name)
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}

private struct RenameTopic: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let name: String
    @State private var typed = ""

    var body: some View {
        let others = model.topics.map(\.name).filter { $0 != name }
        let existing = TopicList.existing(typed, in: others)
        VStack(alignment: .leading, spacing: 12) {
            Text("Rename “\(name)”").font(.headline)
            TextField("Topic name", text: $typed)
            if let existing {
                Text("“\(existing)” already exists. Books that will join it: \(model.count(inTopic: name))")
                    .font(.callout).foregroundStyle(.secondary)
            }
            SheetButtons(action: existing == nil ? "Rename" : "Merge", isReady: TopicList.cleaned(typed) != nil) {
                model.renameTopic(name, to: typed)
            }
        }
        .onAppear { typed = name }
    }
}

private struct MergeTopic: View {
    @Environment(LibraryModel.self) private var model
    let name: String
    let other: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Merge “\(name)” into “\(other)”?").font(.headline)
            Text("Books that move: \(model.count(inTopic: name)). “\(name)” goes away. You can undo this with ⌘Z.")
                .foregroundStyle(.secondary)
            SheetButtons(action: "Merge", isReady: true) { model.renameTopic(name, to: other) }
        }
    }
}

/// Shows where each book would go before the topic is removed.
private struct DissolveTopic: View {
    @Environment(LibraryModel.self) private var model
    let name: String
    @State private var advice: [TopicAdvice]?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Remove “\(name)”?").font(.headline)
            if let advice {
                let clear = Dictionary(grouping: advice.filter(\.isClear)) { $0.choices.first?.topic ?? "" }
                let left = model.count(inTopic: name) - clear.values.reduce(0) { $0 + $1.count }
                Text("Its books go to the topics of the books most like them:").foregroundStyle(.secondary)
                ScrollView {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                        ForEach(clear.keys.sorted { (clear[$0]!.count, $1) > (clear[$1]!.count, $0) }, id: \.self) { topic in
                            row(clear[topic]?.count ?? 0, topic)
                        }
                        if left > 0 { row(left, String(localized: "Unsorted")) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 220)
                .fixedSize(horizontal: false, vertical: true)
                Text("You can undo this with ⌘Z.").font(.callout).foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
            }
            SheetButtons(action: "Remove Topic", isReady: advice != nil) {
                model.dissolveTopic(name, advice: advice ?? [])
            }
        }
        .task { advice = await model.desk.adviceWithout(name, books: model.booksByID) }
    }

    private func row(_ count: Int, _ topic: String) -> some View {
        GridRow {
            Text(count.formatted()).monospacedDigit().gridColumnAlignment(.trailing)
            Text(topic)
        }
    }
}

private struct SheetButtons: View {
    @Environment(\.dismiss) private var dismiss
    let action: LocalizedStringKey
    let isReady: Bool
    let perform: () -> Void

    var body: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button(action) {
                perform()
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!isReady)
        }
    }
}
