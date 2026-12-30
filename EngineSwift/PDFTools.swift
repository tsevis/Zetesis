import Foundation

/// The text and the properties of a PDF: through poppler when it is installed, otherwise through the app's own reader
/// (OCRTool), which prints them in the same form.
struct PDFTools {
    let home: EngineHome

    func run(_ tool: String, _ arguments: [String], appFlag: String, _ file: PosixPath, seconds: Double) throws -> String {
        let command: [String]
        if home.programs.find(tool) != nil {
            command = [tool] + arguments
        } else {
            guard let own = home.ocrTool else { throw HelperProgram.Missing(name: tool) }
            command = [own, appFlag, file.text]
        }
        return String(decoding: try home.programs.output(command, timeout: seconds), as: UTF8.self)
    }
}
