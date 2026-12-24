import SwiftUI
import UniformTypeIdentifiers

/// Saves what the search found as a file: for people, or for other programs.
struct ExportMenu: View {
    enum Format: String { case pdf, html, md, json }

    @Environment(LibraryModel.self) private var model
    let failed: (String) -> Void
    @State private var isExporting = false

    var body: some View {
        Menu {
            Section("To Read") {
                Button("PDF…", systemImage: "doc.richtext") { save(.pdf) }.keyboardShortcut("e")
                Button("Web Page…", systemImage: "globe") { save(.html) }
            }
            Section("For Other Programs") {
                Button("Markdown…", systemImage: "text.alignleft") { save(.md) }
                Button("JSON…", systemImage: "curlybraces") { save(.json) }
            }
        } label: {
            if isExporting { ProgressView().controlSize(.small) } else { Label("Export", systemImage: "square.and.arrow.up") }
        }
        .help("Every book of the search in one file")
        .disabled(!model.isQuerying || isExporting)
    }

    private func save(_ format: Format) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: format.rawValue) ?? .data]
        panel.nameFieldStringValue = MarkdownExport.suggestedName(for: model.outcome.text, as: format.rawValue)
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        isExporting = true
        Task {
            defer { isExporting = false }
            do {
                try await data(format).write(to: url, options: .atomic)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                failed(error.localizedDescription)
            }
        }
    }

    private func data(_ format: Format) async throws -> Data {
        if format == .md { return Data(try await model.exportMarkdown().utf8) }
        let record = try await model.exportRecord()
        return try await Task.detached {
            switch format {
            case .pdf: try SearchPDF(record: record).data()
            case .html, .md: Data(record.html.utf8)
            case .json: try record.json()
            }
        }.value
    }
}
