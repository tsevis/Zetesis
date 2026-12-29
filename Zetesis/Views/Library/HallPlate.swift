import SwiftUI

/// A topic's name on the rail before its bays: engraved in brass, written on a card, or enamelled, as the library is.
struct HallPlate: View {
    let style: LibraryStyle
    let name: String
    let count: Int?
    /// How many books wait on the topic's cart.
    var waiting = 0
    /// The size of its letters, and the most room there is for it.
    let letters: Double, room: Double

    var body: some View {
        VStack(spacing: letters * 0.1) {
            Text(verbatim: name).font(font).tracking(style == .national ? letters * 0.02 : 0)
                .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
            if let count { Text(count, format: .number).font(.system(size: letters * 0.78)).monospacedDigit().opacity(0.62) }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, letters * 0.7)
        .padding(.vertical, letters * 0.36)
        .background { face }
        .overlay(alignment: .topTrailing) {
            if waiting > 0 {
                CartMark(count: waiting).padding(.horizontal, 5).padding(.vertical, 1.5)
                    .background(Capsule().fill(Paper.sheet[0])).environment(\.colorScheme, .light)
                    .fixedSize().offset(x: 8, y: -13)
            }
        }
        .frame(maxWidth: room)
        .compositingGroup()
        .shadow(color: .black.opacity(0.5), radius: letters * 0.22, y: letters * 0.16)
    }

    private var font: Font {
        switch style {
        case .national: .system(size: letters, weight: .semibold, design: .serif)
        case .university: .system(size: letters, weight: .medium, design: .serif)
        case .dexion: .system(size: letters * 0.96, weight: .bold)
        }
    }

    private var ink: Color {
        switch style {
        case .national: Color(.sRGB, red: 0.17, green: 0.10, blue: 0.03)
        case .university: Paper.ink
        case .dexion: Color(.sRGB, red: 0.10, green: 0.15, blue: 0.19)
        }
    }

    @ViewBuilder
    private var face: some View {
        let corner = letters * 0.22
        let shape = RoundedRectangle(cornerRadius: corner)
        switch style {
        case .national:
            shape.fill(LinearGradient(colors: Self.brass, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { shape.inset(by: letters * 0.16).stroke(ink.opacity(0.35), lineWidth: max(letters * 0.045, 0.5)) }
                .overlay { shape.stroke(.white.opacity(0.35), lineWidth: 0.5) }
        case .university:
            shape.fill(LinearGradient(colors: Paper.sheet, startPoint: .top, endPoint: .bottom))
                .overlay { shape.strokeBorder(LinearGradient(colors: Self.brass, startPoint: .top, endPoint: .bottom), lineWidth: max(letters * 0.17, 1.2)) }
        case .dexion:
            shape.fill(Color(.sRGB, red: 0.95, green: 0.95, blue: 0.92))
                .overlay(alignment: .top) { Color(.sRGB, red: 0.78, green: 0.58, blue: 0.16).frame(height: max(letters * 0.2, 1.5)) }
                .clipShape(shape)
                .overlay { shape.stroke(.black.opacity(0.25), lineWidth: 0.5) }
        }
    }

    static let brass = [Color(.sRGB, red: 0.93, green: 0.80, blue: 0.51), Color(.sRGB, red: 0.79, green: 0.61, blue: 0.29),
                                Color(.sRGB, red: 0.89, green: 0.74, blue: 0.43)]
}
