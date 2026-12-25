import SwiftUI

/// The ties the sky can show, each with how it is drawn and how many there are, to turn on and off.
struct GalaxyLegend: View {
    let sky: Sky
    let hasMeaning: Bool
    @Binding var bonds: String
    @Binding var showsClouds: Bool
    @AppStorage("galaxyLegendOpen") private var isOpen = true

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 5) {
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").font(.caption2)
                    Text("What ties the books").font(.caption.weight(.semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen {
                row(isOn: $showsClouds, name: String(localized: "Topics"), count: sky.clouds.count { $0.count > 0 },
                    help: String(localized: "Each topic is a cloud of light in its own colour.")) {
                    Circle().fill(RadialGradient(colors: [CloudColour.of(2), .clear], center: .center, startRadius: 0, endRadius: 8))
                }
                ForEach(Bond.allCases, id: \.self) { bond in
                    row(isOn: shows(bond), name: bond.name, count: sky.lines[bond]?.count ?? 0, help: bond.explanation) {
                        BondMark(bond: bond)
                    }
                }
                Text("A star's size is the book's length. Rays: your other books cite it. Come near, and the stars become the books' covers.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                if !hasMeaning {
                    Text("These books have not been described yet, so they stand by topic.")
                        .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .frame(width: 236, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
    }

    private func shows(_ bond: Bond) -> Binding<Bool> {
        Binding { GalaxyChoice.bonds(in: bonds).contains(bond) } set: { isOn in
            let now = GalaxyChoice.bonds(in: bonds)
            bonds = GalaxyChoice.text(of: isOn ? now.union([bond]) : now.subtracting([bond]))
        }
    }

    private func row(isOn: Binding<Bool>, name: String, count: Int, help: String,
                     @ViewBuilder mark: () -> some View) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack(spacing: 7) {
                mark().frame(width: 26, height: 12)
                Text(name).font(.caption)
                Spacer(minLength: 4)
                Text(count.formatted()).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
            }
            .opacity(isOn.wrappedValue ? 1 : 0.38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }
}

/// A tie as the sky draws it, small.
struct BondMark: View {
    let bond: Bond

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = bond == .copies ? size.width / 2 - 3 : 2
            let (a, b) = (CGPoint(x: inset, y: size.height / 2), CGPoint(x: size.width - inset, y: size.height / 2))
            var style = bond.stroke
            style.lineWidth = max(style.lineWidth, 1.2)
            context.stroke(bond.path(from: a, to: b), with: bond.shading(from: a, to: b, strength: 1), style: style)
            for end in [a, b] {
                context.fill(Path(ellipseIn: CGRect(x: end.x - 1.5, y: end.y - 1.5, width: 3, height: 3)), with: .color(.white))
            }
        }
    }
}

/// The star looked at: the book, and what ties it to others.
struct StarCard: View {
    let sky: Sky
    let star: Int
    let book: Book?

    private static let mostListed = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(book?.title ?? "").font(.callout.weight(.semibold)).lineLimit(2)
            if let author = book?.author, !author.isEmpty { Text(author).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            HStack(spacing: 5) {
                Circle().fill(CloudColour.of(sky.stars[star].cloud)).frame(width: 7, height: 7)
                Text(Topic.displayName(book?.topic ?? "")).font(.caption).lineLimit(1)
            }
            if !ties.isEmpty { Divider().padding(.vertical, 2) }
            ForEach(ties, id: \.title) { tie in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RoundedRectangle(cornerRadius: 1).fill(tie.bond.colour).frame(width: 9, height: 2).offset(y: -3)
                    Text(tie.title).font(.caption)
                    Spacer(minLength: 6)
                    Text(tie.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .padding(10)
        .frame(width: 290, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        .allowsHitTesting(false)
    }

    private struct Row {
        let bond: Bond
        let title: String
        let detail: String
    }

    /// One line for each kind of tie the star has; a citation counts both ways.
    private var ties: [Row] {
        let touches = sky.touching[star]
        return Bond.allCases.flatMap { bond -> [Row] in
            let lines = touches.filter { $0.bond == bond }.compactMap(sky.line)
            guard !lines.isEmpty else { return [] }
            if bond == .cites {
                let (cites, citedBy) = (lines.count { $0.a == star }, lines.count { $0.b == star })
                return (cites > 0 ? [Row(bond: bond, title: String(localized: "Cites"), detail: String(localized: "\(cites) of your books"))] : [])
                    + (citedBy > 0 ? [Row(bond: bond, title: String(localized: "Cited by"), detail: String(localized: "\(citedBy) of your books"))] : [])
            }
            let names = lines.compactMap(\.name).reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }
                .prefix(Self.mostListed).map { sky.names[$0] }
            let detail = names.isEmpty ? String(localized: "\(lines.count) books") : names.joined(separator: ", ")
            return [Row(bond: bond, title: bond.name, detail: detail)]
        }
    }
}
