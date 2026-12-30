import SwiftUI

/// A topic's papers as a course: what to read now, the lessons in their order, what is missing, and the rest.
struct CourseView: View {
    @Environment(LibraryModel.self) private var model
    let topic: String

    var body: some View {
        let course = model.course(of: topic), lessons = course.lessons
        let numbers = Dictionary(uniqueKeysWithValues: lessons.enumerated().map { ($1, $0 + 1) })
        PaperListing {
            CourseHead(topic: topic, course: course).listRowSeparator(.hidden).selectionDisabled()
            ForEach(Course.Part.lessons) { part in
                let books = books(course, part)
                if !books.isEmpty || part == .today && !lessons.isEmpty {
                    Section {
                        ForEach(books) { PaperRow(book: $0, number: numbers[$0.id]) }
                        if part == .today { JustOut(topic: topic) }
                    } header: {
                        PartTitle(part.title)
                    }
                }
            }
            MissingFromCourse(works: model.missingWorks(of: topic))
            let rest = books(course, .further)
            if !rest.isEmpty {
                Section { ForEach(rest) { PaperRow(book: $0) } } header: { if !lessons.isEmpty { PartTitle(Course.Part.further.title) } }
            }
        }
    }

    private func books(_ course: Course, _ part: Course.Part) -> [Book] { (course.papers[part] ?? []).compactMap { model.booksByID[$0] } }
}

struct PartTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title).font(.system(size: 17, weight: .semibold, design: .serif)).foregroundStyle(.primary)
            .padding(.top, 14).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// At the top of a course: its name, how far one is, and the paper to read now.
private struct CourseHead: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    let course: Course

    var body: some View {
        let lessons = course.lessons.count, next = model.nextLesson(of: course)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: Topic.displayName(topic)).font(.system(size: 26, weight: .semibold, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                if lessons > 0 { Text("You have read \(model.lessonsRead(of: course)) of \(lessons)").foregroundStyle(.secondary).monospacedDigit() }
            }
            if let next {
                NextLesson(book: next)
            } else if lessons > 0 {
                Label("You have read the whole course.", systemImage: "checkmark.circle").font(.system(size: 15))
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct NextLesson: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            FirstPage(book: book)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.tray(of: book) == .reading ? "Go On With" : "Read Next").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                Text(model.paperTitle(book)).font(.system(size: 19, weight: .semibold, design: .serif)).lineLimit(3)
                let names = model.paperNames(book)
                if !names.isEmpty { Text(names).font(.system(size: 12)).foregroundStyle(.secondary) }
                PaperReason(book: book)
                HStack {
                    Button("Read", systemImage: "book") {
                        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
                    }
                    .buttonStyle(.borderedProminent)
                    Button("I Have Read It", systemImage: "checkmark") { model.put(book, in: .done) }
                }
                .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoomCard(), in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.1), lineWidth: 1) }
        .contentShape(Rectangle())
        .onTapGesture { model.selectedBookIDs = [book.id] }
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
