import SwiftUI

/// The library, one room at a time. The rooms are the rooms of one house: going to one, the person walks there.
/// Whatever is chosen in a room is told of at its right.
struct RoomsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var way = Way()
    @State private var width = 0.0
    /// The part of the window where the rooms are.
    @State private var stage = CGSize.zero
    @State private var journey = BookJourney()
    let exportFailed: (String) -> Void

    /// Narrower than this, the room bar names only the room on screen: in some languages the names take that much.
    private static let narrow = 1500.0

    var body: some View {
        let room = model.room
        let _ = way.lead(to: room, isStill: reducesMotion, hasStars: model.table.showsGalaxy) { from in
            journey.setOff(from: from, model: model) { room == .library || model.isOnShelf($0) }
        }
        BesidePanel(isOpen: model.isBesideOpen) {
            ZStack {
                RoomView(room: room, exportFailed: exportFailed)
                    .id(room)
                    .transition(Passage(way: way, room: room, size: stage, isStill: reducesMotion))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { stage = $0 }
            .clipped()
            .animation(way.pace(isStill: reducesMotion), value: room)
            .overlay { BookJourneyView(journey: journey, to: room) }
            .environment(journey)
        } beside: {
            BesideView()
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .task(id: colorScheme) { await Stage.prepare(colorScheme) }
        .navigationTitle(model.shelfTitle)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .navigation) { PlacePlate(window: width) }
            ToolbarItem(placement: .principal) {
                RoomBar(room: room, isWaiting: model.waitingCount > 0, isNarrow: width < Self.narrow, enter: model.enter)
            }
            SearchCorner()
        }
    }
}

/// What stands in a room.
private struct RoomView: View {
    @Environment(LibraryModel.self) private var model
    let room: Room
    let exportFailed: (String) -> Void

    var body: some View {
        if model.engine == nil {
            FirstIndexing().frame(maxWidth: .infinity, maxHeight: .infinity).withFoot()
        } else {
            switch room {
            case .library: LibraryRoom()
            case .shelves: ShelvesRoom(exportFailed: exportFailed)
            case .study: StudyView().withFoot()
            case .window: WindowRoom()
            case .galaxy: TableRoom().withFoot()
            case .sorting: SortingRoom()
            case .globe: GlobeRoom().withFoot()
            }
        }
    }
}

/// The books on their shelves, or as a list; during a search, what it found, on the shelves or as passages.
private struct ShelvesRoom: View {
    @Environment(LibraryModel.self) private var model
    let exportFailed: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if model.isQuerying {
                SearchStrip(exportFailed: exportFailed).transition(.move(edge: .top).combined(with: .opacity))
            }
            TopicStrip()
            if model.isQuerying && !model.showsShelves {
                PassagesView().withFoot()
            } else if !model.isQuerying && model.listsBooks {
                BookListView()
            } else {
                ShelfView()
            }
        }
        .animation(.smooth(duration: 0.25), value: model.isQuerying)
    }
}

/// At the right of every room: the book, the paper or the finding that was chosen.
private struct BesideView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        if model.room == .window {
            if model.shelf == .window, let book = model.window.chosen {
                WindowBookView(book: book).id(book.id)
            } else if let book = model.chosenMissingBook {
                MissingBookView(book: book).id(book.id)
            }
        } else if let book = model.selectedBook {
            if model.room == .study { PaperDetailView(book: book).id(book.id) } else { BookDetailView(book: book) }
        } else if model.selectedBookIDs.count > 1 {
            SelectionView()
        }
    }
}

extension LibraryModel {
    var chosenMissingBook: LibraryReport.MissingBook? {
        reportDesk.chosenMissing.flatMap { id in shownReport.missing.first { $0.id == id } }
    }

    fileprivate var isBesideOpen: Bool {
        switch room {
        case .window: shelf == .window ? window.chosen != nil : chosenMissingBook != nil
        case .library: false
        case .shelves, .study, .galaxy, .globe: !selectedBookIDs.isEmpty
        // The rack of copies tells of them where they stand.
        case .sorting: shelf == .suggestions && !selectedBookIDs.isEmpty
        }
    }
}
