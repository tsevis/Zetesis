import CoreTransferable
import Foundation
import Testing

/// Dragged books are read by the shelves here as text, and by AnaZetesis as what its own tests have.
struct HeldBooksTests {
    private func carried() -> NSItemProvider {
        let provider = NSItemProvider()
        provider.register(HeldBooks(library: "/Volumes/Books/", ids: [12, 7]))
        return provider
    }

    @Test func theShelvesReadThemAsText() async throws {
        let text: String = try await withCheckedThrowingContinuation { done in
            _ = carried().loadTransferable(type: String.self) { done.resume(with: $0) }
        }
        #expect(BookDrag.ids(in: [text]) == [12, 7])
    }

    @Test func anaZetesisLearnsTheirLibraryToo() async throws {
        let data: Data = try await withCheckedThrowingContinuation { done in
            _ = carried().loadDataRepresentation(forTypeIdentifier: "com.tsevis.zetesis.books") { data, error in
                done.resume(with: data.map(Result.success) ?? .failure(error ?? CocoaError(.fileReadUnknown)))
            }
        }
        let read = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(read["library"] as? String == "/Volumes/Books/" && read["ids"] as? [Int64] == [12, 7] && read.count == 2)
    }
}
