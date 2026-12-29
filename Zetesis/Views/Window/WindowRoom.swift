import SwiftUI

/// The room of the books the library does not have: a few of them in the shop window, and every one it cites.
struct WindowRoom: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let place = model.place(in: .window)
        Group {
            if place == .lacking {
                MissingBooks().overlay(alignment: .top) { strip(place) }
            } else {
                ShopWindowView().overlay(alignment: .top) { strip(place) }
            }
        }
        .withFoot()
    }

    private func strip(_ place: Shelf) -> some View {
        RoomStrip(places: [RoomPlace("In the Window", Shelf.window), RoomPlace("Not in the Library", .lacking)],
                  place: Binding { place } set: { model.go(to: $0) }) {
            if place == .lacking { MissingTools().roomButtons() } else { WindowTools().roomButtons() }
        }
    }
}
