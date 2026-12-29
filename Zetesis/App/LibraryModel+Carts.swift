import Foundation

/// The carts: beside each topic's shelf, the books of other topics that are like its own.
/// Nothing moves until the person puts a book on the shelf.
extension LibraryModel {
    /// The books waiting for a topic's shelf, the likeliest first: without those sent back and those
    /// that were filed since. Books a person filed elsewhere come last, and only when asked for.
    func cart(for topic: String, withFiledByHand: Bool = false) -> [Book] {
        guard let cart = desk.carts[topic] else { return [] }
        let refused = sentBack[topic] ?? []
        func waiting(_ books: [CartBook], isOpen: Bool) -> [Book] {
            books.compactMap { booksByID[$0.book] }.filter { book in
                book.topic != topic && !refused.contains(book.key)
                    && (book.autoTopic || Topic.isUnsorted(book.topic)) == isOpen
            }
        }
        return waiting(cart.books, isOpen: true) + (withFiledByHand ? waiting(cart.filedByHand, isOpen: false) : [])
    }

    /// The topic whose cart stands under the books on screen: none during a search, and none for the
    /// unsorted books, which are nobody's shelf.
    var cartTopic: String? {
        guard case .topic(let name) = place(in: .shelves), !isQuerying, !Topic.isUnsorted(name), engine != nil else { return nil }
        return name
    }

    /// The carts that hold books, in the order of the topics.
    var carts: [(topic: String, books: [Book])] {
        topics.map { ($0.name, cart(for: $0.name)) }.filter { !$0.1.isEmpty }
    }

    /// Whether books a person filed elsewhere would fit this topic too.
    func hasFiledByHand(for topic: String) -> Bool {
        cart(for: topic, withFiledByHand: true).contains { !$0.autoTopic && !Topic.isUnsorted($0.topic) }
    }

    func hasSentBack(from topic: String) -> Bool { !(sentBack[topic] ?? []).isEmpty }

    /// Puts one book on the shelf: the person chose, so the topic is no longer a guess.
    func shelve(_ book: Book, on topic: String) { setTopic(topic, for: book) }

    /// The book stays where it is and is not gathered for this topic again.
    func sendBack(_ book: Book, from topic: String) {
        guard let library else { return }
        SentBack.add([book.key], to: topic, for: library)
        sentBack = SentBack.load(for: library)
    }

    func bringBack(to topic: String) {
        guard let library else { return }
        SentBack.forget(topic, for: library)
        sentBack = SentBack.load(for: library)
    }
}
