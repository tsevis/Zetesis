import AppKit
import SwiftUI

struct GuideWelcome: View {
    static let artHeight: CGFloat = 300

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: Self.artHeight)
                .overlay { Image(nsImage: Brand.guideArt).resizable().scaledToFill() }
                .clipped()
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Text("Let’s build your library").font(.system(size: 34, weight: .semibold, design: .serif))
                Text("Choose the folders that hold your books, see what was found, and Zetesis reads them and puts them on the shelves.")
                    .font(.title3).foregroundStyle(.secondary)
                Text("Your books are never moved, and only your own notes are written in them.").font(.title3.bold())
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 620)
            .padding(.top, 40)
            .padding(.horizontal, 30)
        }
    }
}

struct GuideFolders: View {
    @Environment(LibraryModel.self) private var model
    @State private var isTargeted = false

    var body: some View {
        let guide = model.guide
        VStack(alignment: .leading, spacing: 10) {
            GuideTitle(title: "Where are your books?",
                       text: "Choose one folder or more. The folders inside them are read too.")
            ForEach(guide.folders, id: \.self) { folder in
                GuideRow(icon: "folder.fill", title: Text(verbatim: folder.lastPathComponent),
                         text: Text(verbatim: folder.deletingLastPathComponent().path(percentEncoded: false))) {
                    if let survey = guide.surveys[folder] {
                        Text("\(survey.readyCount) books").foregroundStyle(.secondary).monospacedDigit()
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    // The first folder of a library in use is the library: Settings changes it.
                    if folder != model.library {
                        Button("Remove Folder", systemImage: "xmark.circle.fill") { guide.remove(folder) }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                            .help("Remove Folder")
                    }
                }
            }
            addArea
            if let refusal = guide.refusal {
                Label(refusal, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        }
    }

    private var addArea: some View {
        Button { model.guide.add(FolderPicker.chooseFolders()) } label: {
            VStack(spacing: 6) {
                Label("Add Folder…", systemImage: "plus").font(.title3.bold()).foregroundStyle(GuideView.clay)
                Text("or drag a folder here from Finder").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 34)
            .background(RoundedRectangle(cornerRadius: 12).fill(GuideView.clay.opacity(isTargeted ? 0.18 : 0.07)))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(GuideView.clay.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [7, 5])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: URL.self) { urls, _ in
            model.guide.add(urls)
            return true
        } isTargeted: { isTargeted = $0 }
    }
}

struct GuideFound: View {
    @Environment(LibraryModel.self) private var model
    @State private var asksHow = false

    var body: some View {
        let guide = model.guide, total = guide.total
        VStack(alignment: .leading, spacing: 10) {
            if guide.isCounting {
                GuideTitle(title: "Counting your books…", text: "A large folder on an external disk takes a little longer.")
                ProgressView().controlSize(.small)
            } else if total.readyCount == 0 {
                GuideTitle(title: "No books to read yet", text: "Go back and choose another folder, or convert the books below first.")
            } else {
                GuideTitle(title: "Found \(total.readyCount) books", text: "These can go on the shelves as they are.")
                GuideRow(icon: "book.closed.fill", title: Text(verbatim: total.formats),
                         text: Text("Scanned books are recognised in the background.")) {
                    Label("Ready", systemImage: "checkmark").foregroundStyle(.green)
                }
            }
            if !total.convertible.isEmpty { ConvertCard(books: total.convertible, formats: total.convertibleFormats) }
            if !guide.isCounting && total.unreadable > 0 {
                GuideRow(icon: "lock.fill", title: Text("\(total.unreadable) Kindle books"),
                         text: Text("AZW3 and KFX files cannot be read or converted here.")) {}
            }
            if !EngineInstall.hasTool("tesseract") { tesseract }
        }
    }

    private var tesseract: some View {
        GuideRow(icon: "text.viewfinder", title: Text("Scanned books in Greek"),
                 text: Text("Optional. They need Tesseract, which you can add at any time.")) {
            Button("How?") { asksHow = true }
                .popover(isPresented: $asksHow, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("To read scanned Greek books, install it in Terminal:")
                        Text(verbatim: "brew install tesseract tesseract-lang").font(.body.monospaced()).textSelection(.enabled)
                    }
                    .padding(16)
                }
        }
    }
}

/// Books of other formats, and the way to make them PDF.
struct ConvertCard: View {
    let books: [URL]
    let formats: String

    static func explanation(_ formats: String) -> LocalizedStringKey {
        "\(formats). Biblioteca turns them into PDF beside the originals, and Zetesis then adds them by itself."
    }

    var body: some View {
        GuideRow(icon: "arrow.triangle.2.circlepath", title: Text("\(books.count) books in other formats"),
                 text: Text(Self.explanation(formats)),
                 isMarked: true) {
            ConvertButton(books: books).fixedSize()
        }
    }
}

struct ConvertButton: View {
    let books: [URL]
    @State private var isInstalled = Biblioteca.isInstalled

    var body: some View {
        Button(isInstalled ? "Convert to PDF with Biblioteca…" : "Get Biblioteca…") { Biblioteca.convert(books) }
            .buttonStyle(.borderedProminent)
            .help(isInstalled ? "Opens Biblioteca with these books in its list"
                              : "Opens Biblioteca’s page on GitHub")
            // Installed meanwhile: the button changes when Zetesis comes to the front again.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                isInstalled = Biblioteca.isInstalled
            }
    }
}
