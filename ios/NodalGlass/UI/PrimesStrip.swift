import SwiftUI

/// Primes mode's strip along the bottom of the picture: the summed wave around the marker, with the
/// whole numbers underneath. Numbers the wave has found light up. A port of the web app's `drawStrip`.
struct PrimesStrip: View {
    let conductor: Conductor

    private static let sand = Color(red: 0xE6 / 255, green: 0xD3 / 255, blue: 0xAE / 255)
    private static let bright = Color(red: 0xF0 / 255, green: 0xE1 / 255, blue: 0xC2 / 255)
    private static let dim = Color(red: 163 / 255, green: 157 / 255, blue: 176 / 255)
    private static let ink = Color(red: 11 / 255, green: 10 / 255, blue: 16 / 255)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            Canvas { context, size in
                // The date is read only so the canvas redraws on every tick of the timeline.
                _ = timeline.date
                draw(&context, size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ c: inout GraphicsContext, _ size: CGSize) {
        let p = conductor.primes
        guard let wave = p.wave, size.width > 0, size.height > 0 else { return }
        let w = size.width, h = size.height
        c.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [.init(color: Self.ink.opacity(0), location: 0), .init(color: Self.ink.opacity(0.76), location: 0.28),
                             .init(color: Self.ink.opacity(0.9), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

        // The marker sits about two thirds of the way across, with what is coming on its right.
        let span = w < 520 ? 8.0 : 13.0, xa = p.x - span * 0.68, xb = xa + span
        func X(_ x: Double) -> CGFloat { CGFloat((x - xa) / span) * w }
        let yTop = h * 0.44, yBase = h - 24, y0 = yBase - (yBase - yTop) * 0.14
        let columns = max(2, Int(w.rounded()))
        var values = [Float?](repeating: nil, count: columns + 1)
        var top: Float = 1.1
        for j in 0...columns {
            let v = wave.maxValue(from: xa + span * Double(j) / Double(columns), to: xa + span * Double(j + 1) / Double(columns))
            values[j] = v
            if let v, v > top { top = v }
        }
        let scale = (y0 - yTop) / CGFloat(top)
        func Y(_ v: Float) -> CGFloat { y0 - CGFloat(max(v, -0.15 * top)) * scale }
        let cx = X(p.x)

        c.fill(Path(CGRect(x: 0, y: y0, width: w, height: 1)), with: .color(Theme.text.opacity(0.13)))
        var line = Path()
        var pen = false
        for j in 0...columns {
            guard let v = values[j] else { pen = false; continue }
            let point = CGPoint(x: (CGFloat(j) + 0.5) / CGFloat(columns) * w, y: Y(v))
            if pen { line.addLine(to: point) } else { line.move(to: point); pen = true }
        }
        let stroke = StrokeStyle(lineWidth: 1.6, lineJoin: .round)
        // Bright where the marker has been, faint where it has yet to go.
        c.drawLayer { layer in
            layer.clip(to: Path(CGRect(x: 0, y: 0, width: max(0, cx), height: h)))
            layer.stroke(line, with: .color(Self.sand), style: stroke)
        }
        c.drawLayer { layer in
            layer.clip(to: Path(CGRect(x: cx, y: 0, width: max(0, w - cx), height: h)))
            layer.stroke(line, with: .color(Self.sand.opacity(0.36)), style: stroke)
        }

        let first = max(2, Int(xa.rounded(.up))), last = min(100, Int(xb.rounded(.down)))
        if first <= last {
            for n in first...last {
                let x = X(Double(n)), hit = p.found.contains(n)
                let fresh = hit && p.last?.n == n && conductor.now() - (p.last?.at ?? 0) < 0.8
                let color = hit ? Self.bright : Double(n) <= p.x ? Self.dim.opacity(0.8) : Self.dim.opacity(0.42)
                c.fill(Path(CGRect(x: x - 0.5, y: yBase, width: 1, height: 4)), with: .color(color))
                let label = Text(String(n))
                    .font(.system(size: fresh ? 14 : 11, weight: hit ? .medium : .regular, design: .monospaced))
                    .foregroundColor(color)
                c.draw(label, at: CGPoint(x: x, y: h - 6), anchor: .bottom)
            }
        }
        c.fill(Path(CGRect(x: cx - 0.5, y: yTop - 4, width: 1, height: yBase - yTop + 8)), with: .color(Self.bright.opacity(0.85)))
        let caption = Text("Sum of " + Primes.zerosWord(wave.zeroCount))
            .font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.text.opacity(0.82))
        c.draw(caption, at: CGPoint(x: 12, y: yTop - 12), anchor: .bottomLeading)
        // Only where both captions fit side by side. On a phone the tally is in the controls instead.
        if w >= 560 && p.peaks > 0 {
            let tally = Text("\(p.onTarget) of \(p.peaks) peaks on primes or their powers")
                .font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.text.opacity(0.82))
            c.draw(tally, at: CGPoint(x: w - 12, y: yTop - 12), anchor: .bottomTrailing)
        }
    }
}
