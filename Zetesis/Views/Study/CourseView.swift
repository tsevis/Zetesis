import SwiftUI

/// A topic's papers as a course on the board: what to read now, the lessons on their ledges, and the rest when it is asked for.
struct CourseView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let topic: String
    @State private var board = CGSize.zero
    @State private var open: CourseExtra?
    @FocusState private var hasKeys: Bool

    var body: some View {
        let course = model.course(of: topic), layout = BoardLayout(board)
        let shown = CourseShelves(course, parts: parts(of: course), across: layout.across)
        HStack(alignment: .top, spacing: BoardLayout.gap) {
            if !layout.isStacked && !course.lessons.isEmpty {
                ScrollView { CourseLectern(topic: topic, course: course, layout: layout).padding(.bottom, 12) }
                    .scrollBounceBehavior(.basedOnSize).scrollIndicators(.never)
                    .frame(width: layout.lectern)
            }
            ScrollViewReader { scroller in
                ScrollView { ledges(course, shown, layout) }
                    .focusable().focusEffectDisabled().focused($hasKeys)
                    .onMoveCommand { walk($0, on: shown, scroller) }
                    .onKeyPress(.return, action: readChosen)
                    .task(id: model.study.sought) { await goToSought(in: course, across: layout.across, scroller) }
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { board = $0 }
    }

    /// A topic that is no course has all its papers on the board at once.
    private func parts(of course: Course) -> [Course.Part] {
        course.lessons.isEmpty || open == .further ? Course.Part.allCases : Course.Part.lessons
    }

    private func ledges(_ course: Course, _ shown: CourseShelves, _ layout: BoardLayout) -> some View {
        let next = model.nextLesson(of: course)?.id, isCourse = !course.lessons.isEmpty
        let lessons = shown.shelves.filter { $0.part != .further }, rest = shown.shelves.filter { $0.part == .further }
        return LazyVStack(alignment: .leading, spacing: 16) {
            if !isCourse {
                CourseTitle(topic: topic).padding(.bottom, 6)
            } else if layout.isStacked {
                CourseLectern(topic: topic, course: course, layout: layout).padding(.bottom, 10)
            }
            ForEach(lessons) { ledge($0, next, layout) }
            if isCourse { CourseExtras(topic: topic, further: course.papers[.further]?.count ?? 0, isCourse: true, open: $open) }
            ForEach(rest) { ledge($0, next, layout) }
            if !isCourse && !model.missingWorks(of: topic).isEmpty {
                CourseExtras(topic: topic, further: 0, isCourse: false, open: $open)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 20)
    }

    private func ledge(_ shelf: CourseShelves.Shelf, _ next: Int64?, _ layout: BoardLayout) -> some View {
        PaperShelf(shelf: shelf, books: shelf.papers.compactMap { model.booksByID[$0] }, layout: layout, next: next,
                   hasTitle: shelf.part != .further, choose: choose)
            .id(shelf.id)
    }

    /// With ⌘ one more is chosen, or one less.
    private func choose(_ book: Book) {
        hasKeys = true
        model.selectedBookIDs = NSEvent.modifierFlags.contains(.command) ? model.selectedBookIDs.symmetricDifference([book.id]) : [book.id]
    }

    private func walk(_ direction: MoveCommandDirection, on shown: CourseShelves, _ scroller: ScrollViewProxy) {
        let step: CourseShelves.Step
        switch direction {
        case .left: step = .left
        case .right: step = .right
        case .up: step = .up
        case .down: step = .down
        @unknown default: return
        }
        guard let paper = shown.neighbour(of: model.selectedBookIDs.first, step) else { return }
        model.selectedBookIDs = [paper]
        if let shelf = shown.shelf(of: paper) { withAnimation { scroller.scrollTo(shelf.id) } }
    }

    private func readChosen() -> KeyPress.Result {
        guard model.selectedBookIDs.count == 1, let book = model.selectedBookIDs.first.flatMap({ model.booksByID[$0] }) else { return .ignored }
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
        return .handled
    }

    /// A paper that something else led to may stand among the rest, which is put away.
    private func goToSought(in course: Course, across: Int, _ scroller: ScrollViewProxy) async {
        guard let paper = model.study.sought else { return }
        if course.part(of: paper) == .further { open = .further }
        let all = CourseShelves(course, parts: Course.Part.allCases, across: across)
        // The ledges of the rest are there only after the next drawing.
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled else { return }
        if let shelf = all.shelf(of: paper) { scroller.scrollTo(shelf.id, anchor: .center) }
        model.study.sought = nil
    }
}

/// What a course has besides its lessons.
enum CourseExtra {
    case justOut, missing, further
}

/// Under the lessons, what else there is: put away until it is asked for, one at a time.
private struct CourseExtras: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    let further: Int
    let isCourse: Bool
    @Binding var open: CourseExtra?

    private static let widest = 760.0

    var body: some View {
        let missing = model.missingWorks(of: topic)
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { buttons(missing.count) }
                VStack(alignment: .leading, spacing: 8) { buttons(missing.count) }
            }
            Group {
                if open == .missing { MissingFromCourse(works: missing) }
                if open == .justOut && isCourse && model.shoots.isOnline { JustOut(topic: topic) }
            }
            .frame(maxWidth: Self.widest, alignment: .leading)
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private func buttons(_ missing: Int) -> some View {
        if isCourse {
            if model.shoots.isOnline { button("Just Out", model.newPapers(for: topic).count, .justOut) } else { JustOut(topic: topic) }
        }
        if missing > 0 { button("Missing from the Course", missing, .missing) }
        if further > 0 { button(Course.Part.further.title, further, .further) }
    }

    private func button(_ title: LocalizedStringKey, _ count: Int, _ extra: CourseExtra) -> some View {
        let isOpen = open == extra
        return Button { open = isOpen ? nil : extra } label: {
            HStack(spacing: 7) {
                Text(title).fontWeight(.medium)
                Text(count, format: .number).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).rotationEffect(.degrees(isOpen ? 90 : 0)).accessibilityHidden(true)
            }
            .font(.system(size: 13))
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 14).frame(height: 32)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .floating()
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

struct PartTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title).font(.system(size: 18, weight: .semibold, design: .serif)).foregroundStyle(.primary)
            .accessibilityAddTraits(.isHeader)
    }
}

extension Course.Part {
    var title: LocalizedStringKey {
        switch self {
        case .basics: "The Basics"
        case .later: "What Came Next"
        case .today: "Today"
        case .further: "Further Reading"
        }
    }
}
