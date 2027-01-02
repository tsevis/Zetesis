import SwiftUI

/// What can be done with a topic.
struct TopicMenu: View {
    @Environment(LibraryModel.self) private var model
    let name: String
    let ask: (TopicTask) -> Void
    @AppStorage("cartShowsFiledByHand") private var cartShowsFiledByHand = false

    var body: some View {
        if !Topic.isUnsorted(name) {
            AskTopicButton(name: name)
            Button("Rename…") { ask(.rename(name)) }
            if model.count(inTopic: name) > 0 {
                Menu("Merge Into") {
                    ForEach(model.namedTopics.filter { $0 != name }, id: \.self) { other in
                        Button(other) { ask(.merge(name, into: other)) }
                    }
                }
                Divider()
                Button("Remove Topic…") { ask(.dissolve(name)) }
            } else {
                Button("Remove Topic") { model.removeTopic(name) }
            }
            cart
        }
    }

    /// What fills a topic's cart again. Kept here because an empty cart is not on screen to ask.
    @ViewBuilder
    private var cart: some View {
        let hasFiledByHand = model.hasFiledByHand(for: name), hasSentBack = model.hasSentBack(from: name)
        if hasFiledByHand || hasSentBack {
            Divider()
            if hasFiledByHand { Toggle("Also Books I Filed Myself", isOn: $cartShowsFiledByHand) }
            if hasSentBack { Button("Bring Back the Books I Sent Away") { model.bringBack(to: name) } }
        }
    }
}
