import SwiftUI

struct HabloCard<Content: View>: View {
    @Environment(\.hablo) private var palette
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(palette.line, lineWidth: 1)
            )
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let rows = rows(width: width, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for item in row.items {
                item.view.place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(width: item.size.width, height: item.size.height)
                )
                x += item.size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if current.width + size.width > width, !current.items.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.items.append(Item(view: subview, size: size))
            current.width += size.width + spacing
            current.height = max(current.height, size.height)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }

    private struct Item {
        let view: LayoutSubview
        let size: CGSize
    }

    private struct Row {
        var items: [Item] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }
}

struct TutorCaption: View {
    @Environment(\.hablo) private var palette
    var bits: [SpeechBit]
    var index: Int
    var live: Bool

    var body: some View {
        Group {
            if bits.isEmpty {
                EmptyView()
            } else if live, bits.indices.contains(index) {
                styled(bits[index])
            } else {
                Text(combined)
                    .multilineTextAlignment(.center)
                    .lineLimit(5)
            }
        }
        .frame(maxWidth: .infinity, minHeight: bits.isEmpty ? 0 : 88, alignment: .top)
    }

    private func styled(_ bit: SpeechBit) -> some View {
        Text(bit.text)
            .font(font(for: bit))
            .foregroundStyle(color(for: bit))
            .multilineTextAlignment(.center)
            .lineLimit(4)
    }

    private var combined: AttributedString {
        var result = AttributedString()
        for (offset, bit) in bits.enumerated() {
            if offset > 0 { result += AttributedString(" ") }
            var piece = AttributedString(bit.text)
            piece.font = .system(.title2, design: .rounded).weight(bit.language == "es" ? .semibold : .regular)
            piece.foregroundColor = color(for: bit)
            result += piece
        }
        return result
    }

    private func font(for bit: SpeechBit) -> Font {
        .system(.title2, design: .rounded).weight(bit.language == "es" ? .semibold : .regular)
    }

    private func color(for bit: SpeechBit) -> Color {
        bit.language == "es" ? palette.accent : palette.muted
    }
}

struct PaceControl: View {
    @Environment(\.hablo) private var palette
    @Binding var pace: PlaybackSpeed
    var replaySlow: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            ForEach(PlaybackSpeed.allCases) { speed in
                Button(speed.title) { pace = speed }
                    .font(.system(.subheadline, design: .rounded).weight(pace == speed ? .semibold : .regular))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(pace == speed ? palette.accent : palette.card, in: Capsule())
                    .foregroundStyle(pace == speed ? palette.accentInk : palette.ink)
            }
            if let replaySlow {
                Button("Slow") { replaySlow() }
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(palette.ink)
            }
        }
        .buttonStyle(.plain)
    }
}

struct AccentKeys: View {
    @Environment(\.hablo) private var palette
    var insert: (String) -> Void

    private let keys = ["á", "é", "í", "ó", "ú", "ñ", "ü", "¿", "¡"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(keys, id: \.self) { key in
                Button(key) { insert(key) }
                    .font(.body)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.line))
            }
        }
        .foregroundStyle(palette.ink)
    }
}

struct WordTokens: View {
    @Environment(\.hablo) private var palette
    let text: String
    var onTap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, part in
                let token = String(part)
                Button(token) { onTap(token) }
                    .buttonStyle(.plain)
                    .font(HabloFont.spanish(.body))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 2)
            }
        }
    }
}
