import SwiftUI

/// The web app's colors.
enum Theme {
    static let ink = Color(red: 0x0B / 255, green: 0x0A / 255, blue: 0x10 / 255)
    static let text = Color(red: 0xEC / 255, green: 0xE5 / 255, blue: 0xD8 / 255)
    static let muted = Color(red: 0xA3 / 255, green: 0x9D / 255, blue: 0xB0 / 255)
    static let sand = Color(red: 0xE6 / 255, green: 0xD3 / 255, blue: 0xAE / 255)
    static let sandInk = Color(red: 0x1C / 255, green: 0x17 / 255, blue: 0x0E / 255)
    static let overlay = Color(red: 0x0B / 255, green: 0x0A / 255, blue: 0x10 / 255).opacity(0.74)
}

extension Color {
    init(hex: String) {
        let c = RGB(hex: hex) ?? RGB(r: 1, g: 1, b: 1)
        self.init(red: Double(c.r), green: Double(c.g), blue: Double(c.b))
    }

    /// `#RRGGBB` in sRGB, with anything outside the screen's range clipped.
    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}

/// Lays chips out in rows, wrapping to a new row when one is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(width: bounds.width, subviews: subviews)
        for (i, origin) in rows.origins.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (origins: [CGPoint], width: CGFloat, height: CGFloat) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (origins, widest, y + rowHeight)
    }
}

/// A rounded pill button, filled when selected.
struct Chip: View {
    let title: String
    var selected = false
    var monospaced = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(monospaced ? .footnote.monospaced() : .subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(selected ? Theme.sand : Color.white.opacity(0.09), in: Capsule())
                .foregroundStyle(selected ? Theme.sandInk : Theme.text)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A labeled slider with its value shown on the right.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(format(value)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.muted)
            }
            Slider(value: Binding(get: { value }, set: { value = snap($0) }), in: range)
                .accessibilityLabel(title)
                .accessibilityValue(format(value))
        }
    }

    /// Snaps to the step here, rather than giving the slider a step, so it stays smooth and unticked.
    private func snap(_ v: Double) -> Double {
        let snapped = (v / step).rounded() * step
        return min(range.upperBound, max(range.lowerBound, (snapped * 1000).rounded() / 1000))
    }
}
