import Foundation

/// How far the window is with looking for books, for the bar that asks for a little patience.
struct WindowProgress: Equatable, Sendable {
    enum Step: Sendable {
        /// The open services are asked, one question after the other.
        case asking
        /// The library's own books are read for the names of what was found.
        case checking
        /// What is left is compared with the books of the topic.
        case choosing
    }

    var step = Step.asking
    /// Questions answered, of all.
    var answered = 0
    var questions = 1
    /// Books the services proposed so far.
    var proposed = 0

    /// The part of the way that the questions are, and the end of the checking.
    private static let asked = 0.6, checked = 0.9

    /// From 0 to 1; it never goes back.
    var done: Double {
        switch step {
        case .asking: Self.asked * Double(answered) / Double(max(questions, 1))
        case .checking: Self.asked
        case .choosing: Self.checked
        }
    }
}
