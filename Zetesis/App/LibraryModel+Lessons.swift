import Foundation

/// What the person teaches the shop window about a topic. ⌘Z takes a lesson back.
extension LibraryModel {
    /// The book is not about the topic of the window, and neither are those like it. Other topics may have it.
    func refuse(_ book: WindowBook) {
        guard let topic = windowTopic else { return }
        let known = evidence.first { $0.book.id == book.id }
        let about = known?.about ?? "", before = bookCount(inWindow: topic)
        teach(topic, meaning: known?.vector.map { [about: $0] } ?? [:]) { $0.refusing(book, about: about) }
        window.learned = .init(topic: topic, book: book, others: max(before - bookCount(inWindow: topic) - 1, 0))
        window.chosen = nil
    }

    /// The book is about the topic after all.
    func forget(_ refusal: TopicLessons.Refusal, in topic: String) { teach(topic) { $0.forgetting(refusal) } }

    /// The words to ask about a topic with; nil for those Zetesis picks.
    func ask(about topic: String, with words: [String]?) { teach(topic) { $0.asking(with: words) } }

    private func teach(_ topic: String, meaning: [String: [Float]] = [:], _ change: (TopicLessons) -> TopicLessons) {
        guard let library else { return }
        setLessons(change(window.lessons[topic] ?? TopicLessons()), for: topic, meaning: meaning, in: library)
    }

    private func setLessons(_ lessons: TopicLessons, for topic: String, meaning: [String: [Float]] = [:], in library: URL) {
        let before = window.lessons[topic] ?? TopicLessons()
        guard lessons != before else { return }
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                if model.library == library { model.setLessons(before, for: topic, in: library) }
            }
        }
        undoManager?.setActionName(String(localized: "Teach the Window"))
        window.learned = nil
        window.learn(window.lessons.merging([topic: lessons]) { _, new in new }, meaning: meaning, in: library)
    }

    private func bookCount(inWindow topic: String) -> Int {
        let shelves = windowShelves(for: topic)
        return shelves.toBuy.count + shelves.free.count
    }
}
