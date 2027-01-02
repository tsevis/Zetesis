import SwiftUI

/// The room of the books the library does not have: a few of them in the shop window, every one it cites, what the
/// person finds on the internet, and what they want.
struct WindowRoom: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let place = model.place(in: .window)
        Group {
            switch place {
            case .lacking: MissingBooks().overlay(alignment: .top) { strip(place) }
            case .finding: FindView().overlay(alignment: .top) { strip(place) }
            case .wanted: WantedView().overlay(alignment: .top) { strip(place) }
            default: ShopWindowView().overlay(alignment: .top) { strip(place) }
            }
        }
        .withFoot()
    }

    private func strip(_ place: Shelf) -> some View {
        RoomStrip(places: [RoomPlace("In the Window", Shelf.window), RoomPlace("Not in the Library", .lacking),
                           RoomPlace("Find", .finding), RoomPlace("Wanted", .wanted)],
                  place: Binding { place } set: { model.go(to: $0) }) {
            switch place {
            case .lacking: MissingTools().roomButtons()
            case .finding: EmptyView()
            case .wanted: WantedTools().roomButtons()
            default: WindowTools().roomButtons()
            }
        }
    }
}
