import SwiftUI

/// The middle column for My Library: books the library cites and lacks, or has more than once.
struct ReportView: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var desk = model.reportDesk
        let shown = model.shownReport
        VStack(spacing: 0) {
            Picker("My Library", selection: $desk.tab) {
                Text("Missing").tag(ReportDesk.Tab.missing)
                Text("Duplicates").tag(ReportDesk.Tab.duplicates)
                if !desk.toConvert.convertible.isEmpty { Text("Other Formats").tag(ReportDesk.Tab.convert) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)
            Divider()
            switch desk.tab {
            case .missing: missing(shown.missing, chosen: $desk.chosenMissing)
            case .duplicates: duplicates(shown.duplicates, chosen: $desk.chosenDuplicates)
            case .convert: otherFormats(desk.toConvert.convertible)
            }
            if !desk.hidden.isEmpty && desk.tab != .convert {
                Divider()
                HStack {
                    Text("Hidden: \(desk.hidden.count)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Show Again") { model.showHiddenFindings() }.buttonStyle(.link)
                }
                .font(.callout)
                .padding(10)
            }
        }
        .task(id: model.booksRevision) {
            if let library = model.library { await desk.findOtherFormats(library: library) }
        }
    }

    private func missing(_ books: [LibraryReport.MissingBook], chosen: Binding<String?>) -> some View {
        List(books, selection: chosen) { MissingRow(book: $0).tag($0.id) }
            .overlay { if books.isEmpty { empty } }
    }

    private func otherFormats(_ books: [URL]) -> some View {
        List(books, id: \.self) { book in
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: book.lastPathComponent).font(.headline).lineLimit(2)
                Text(verbatim: book.deletingLastPathComponent().lastPathComponent).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.vertical, 3)
        }
    }

    private func duplicates(_ groups: [LibraryReport.DuplicateGroup],
                            chosen: Binding<LibraryReport.DuplicateGroup?>) -> some View {
        List(selection: chosen) {
            ForEach(LibraryReport.Kind.allCases, id: \.self) { kind in
                let ofKind = groups.filter { $0.kind == kind }
                if !ofKind.isEmpty {
                    Section("\(kind.label) · \(ofKind.count)") {
                        ForEach(ofKind, id: \.self) { DuplicateRow(group: $0).tag($0) }
                    }
                }
            }
        }
        .overlay { if groups.isEmpty { empty } }
    }

    @ViewBuilder
    private var empty: some View {
        if model.reportDesk.isReady {
            ContentUnavailableView("Nothing to Show", systemImage: "checkmark.circle")
        } else {
            ContentUnavailableView("Not Ready Yet", systemImage: "books.vertical",
                                   description: Text("The report is made after the next update of the index."))
        }
    }
}

extension LibraryReport.Kind {
    var label: String {
        switch self {
        case .file: String(localized: "Same File")
        case .text: String(localized: "Same Text, Another File")
        case .edition: String(localized: "Another Edition or Scan")
        case .contained: String(localized: "One Inside the Other")
        }
    }
}

struct MissingRow: View {
    let book: LibraryReport.MissingBook

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(book.mainTitle).font(.headline).lineLimit(2)
                Spacer(minLength: 4)
                Text("\(book.count) books")
                    .font(.caption.monospacedDigit().bold())
                    .padding(.horizontal, 6)
                    .background(Capsule().fill(.quaternary))
                    .help("Your books that cite it")
            }
            Text([book.author, book.year].filter { !$0.isEmpty }.joined(separator: " · "))
                .foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}

struct DuplicateRow: View {
    @Environment(LibraryModel.self) private var model
    let group: LibraryReport.DuplicateGroup

    var body: some View {
        if let first = group.books.first.flatMap({ model.booksByID[$0] }) {
            HStack(spacing: 10) {
                KeptCover(book: first, size: .tile).frame(width: 34, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(first.title).font(.headline).lineLimit(2)
                    if !first.author.isEmpty { Text(first.author).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 4)
                Text(verbatim: "×\(group.books.count)")
                    .font(.caption.monospacedDigit().bold())
                    .padding(.horizontal, 6)
                    .background(Capsule().fill(.quaternary))
            }
            .padding(.vertical, 3)
        }
    }
}

/// The cover the shelves keep for a book, or a plain one until it is made.
struct KeptCover: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let size: CoverDesk.Size
    @State private var cover: CGImage?

    var body: some View {
        Group {
            if let cover {
                Image(decorative: cover, scale: 1).resizable().aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: 3).fill(.quaternary)
                    .overlay(Image(systemName: "book.closed").foregroundStyle(.tertiary))
            }
        }
        .task(id: book.id) {
            let kept = await model.covers.picture(book.key, size)
            if !Task.isCancelled { cover = kept }
        }
    }
}
