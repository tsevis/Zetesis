import SwiftUI

extension Snippet {
    /// The passage with matched words in bold on a highlighter background.
    var attributed: AttributedString {
        parts.reduce(into: AttributedString()) { result, part in
            var piece = AttributedString(part.text)
            if part.isMatch {
                piece.inlinePresentationIntent = .stronglyEmphasized
                piece.backgroundColor = House.accent.opacity(0.16)
            }
            result += piece
        }
    }
}

/// A small quiet label with the book's topic; "auto" when the engine guessed it.
struct TopicChip: View {
    let book: Book

    var body: some View {
        FilingChip {
            Text(Topic.displayName(book.topic)).lineLimit(1)
            if book.autoTopic {
                Image(systemName: "sparkles").help("The topic was given automatically")
            }
        }
    }
}

/// What a book is filed under, in small letters.
struct FilingChip<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 3) { content }
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(.primary.opacity(0.06)))
            .foregroundStyle(.secondary)
    }
}
