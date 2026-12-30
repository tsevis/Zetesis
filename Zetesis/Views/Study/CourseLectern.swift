import SwiftUI

/// Beside the ledges: the course, how far one is, and the paper to read now, open on a ledge of its own.
struct CourseLectern: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    let course: Course
    let layout: BoardLayout

    var body: some View {
        let lessons = course.lessons, next = model.nextLesson(of: course)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                CourseTitle(topic: topic)
                HStack(spacing: 10) {
                    if lessons.count <= LessonDots.most { LessonDots(course: course, next: next?.id) }
                    Text("\(model.lessonsRead(of: course)) of \(lessons.count)").font(.system(size: 13)).monospacedDigit().foregroundStyle(.secondary)
                        .accessibilityLabel(Text("You have read \(model.lessonsRead(of: course)) of \(lessons.count)"))
                }
            }
            if let next {
                NextLesson(book: next, layout: layout)
            } else {
                Label("You have read the whole course.", systemImage: "checkmark.circle").font(.system(size: 15))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CourseTitle: View {
    let topic: String

    var body: some View {
        Text(verbatim: Topic.displayName(topic)).font(.system(size: 26, weight: .semibold, design: .serif)).lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A dot for each lesson, full when it was read.
private struct LessonDots: View {
    @Environment(LibraryModel.self) private var model
    let course: Course
    let next: Int64?

    /// More of them would not fit beside the count.
    static let most = 14

    var body: some View {
        HStack(spacing: 5) {
            ForEach(course.lessons, id: \.self) { id in
                let isRead = model.booksByID[id].flatMap(model.tray) == .done
                Circle().strokeBorder(id == next ? AnyShapeStyle(House.accent) : AnyShapeStyle(.secondary), lineWidth: id == next ? 2 : 1.3)
                    .background { if isRead { Circle().fill(.primary) } }
                    .frame(width: 10, height: 10)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct NextLesson: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book
    let layout: BoardLayout

    var body: some View {
        if layout.isStacked {
            HStack(alignment: .top, spacing: 20) {
                page.frame(width: layout.open * FirstPage.aspect + 30)
                words
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                call
                page
                words
            }
        }
    }

    private var call: some View {
        Text(model.tray(of: book) == .reading ? "Go On With" : "Read Next").font(.system(size: 14, weight: .semibold)).foregroundStyle(House.accent)
    }

    private var page: some View {
        Button(action: read) { FirstPage(book: book, height: layout.open) }.buttonStyle(.plain).help("Read")
            .frame(maxWidth: .infinity)
            .padding(.bottom, CourseLedge.height - CourseLedge.standing)
            .background(alignment: .top) { CourseLedge().padding(.top, layout.open - CourseLedge.standing) }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            if layout.isStacked { call }
            Text(model.paperTitle(book)).font(.system(size: 18, weight: .semibold, design: .serif)).lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            let names = model.paperNames(book)
            if !names.isEmpty { Text(names).font(.system(size: 13)).foregroundStyle(.secondary) }
            PaperReason(book: book)
            HStack {
                Button("Read", systemImage: "book", action: read).buttonStyle(.borderedProminent)
                Button("I Have Read It", systemImage: "checkmark") { model.put(book, in: .done) }.buttonStyle(.bordered)
            }
            .controlSize(.large)
            .padding(.top, 10)
        }
    }

    private func read() { openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil)) }
}
