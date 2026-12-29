import SwiftUI

/// The first page of a paper that has no picture yet: its title, who wrote it, and lines of print.
struct PaperSheet: View {
    let title: String
    let byline: String
    let size: CGSize

    /// The size the letters are drawn for; a narrower sheet has them smaller.
    private static let fullWidth = 250.0

    var body: some View {
        let scale = max(size.width / Self.fullWidth, 0.42)
        VStack(alignment: .leading, spacing: 5 * scale) {
            Text(title).font(.system(size: 19 * scale, weight: .semibold, design: .serif))
                .lineLimit(4).minimumScaleFactor(0.7).foregroundStyle(Paper.ink)
            if !byline.isEmpty {
                Text(byline).font(.system(size: 10.5 * scale)).lineLimit(1).truncationMode(.tail).foregroundStyle(Paper.ink.opacity(0.6))
            }
            PrintedLines().padding(.top, 4 * scale)
        }
        .padding(.horizontal, 20 * scale)
        .padding(.top, 20 * scale)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(LinearGradient(colors: Paper.sheet, startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 1.5))
    }
}

/// The colours of the paper and of the thread.
enum Paper {
    static let sheet = [Color(.sRGB, red: 0.985, green: 0.98, blue: 0.965), Color(.sRGB, red: 0.94, green: 0.932, blue: 0.912)]
    static let ink = Color(.sRGB, red: 0.13, green: 0.12, blue: 0.11)
    static let thread = Color(.sRGB, red: 0.886, green: 0.349, blue: 0.169)
}

/// Two columns of print, for a paper whose first page has no picture yet.
struct PrintedLines: View {
    var body: some View {
        Canvas { context, size in
            let column = (size.width - 10) / 2, step = max(size.height / 38, 3.5)
            for x in [0, column + 10] {
                for (n, y) in stride(from: 0, to: size.height, by: step).enumerated() {
                    let width = column * (n % 9 == 8 ? 0.6 : 1 - Double(n * 7 % 5) / 60)
                    context.fill(Path(CGRect(x: x, y: y, width: width, height: step * 0.32)), with: .color(Paper.ink.opacity(0.2)))
                }
            }
        }
    }
}
