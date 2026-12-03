import SwiftUI

/// Shared animation timings: short, eased, never bouncy.
enum Motion {
    static let standard = Animation.easeOut(duration: 0.25)
}

extension View {
    /// Cross-fades a value-driven view (numbers, arrows) when the value changes.
    func valueFade<V: Hashable>(_ value: V) -> some View {
        id(value).transition(.opacity.animation(Motion.standard))
    }
}

/// A number that counts smoothly from its old value to the new one.
struct CountingNumber: View, Animatable {
    var value: Double
    var prefix = ""

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(prefix + Int(value.rounded()).formatted())
    }
}

/// Tiny line chart of recent values. Draws a faint flat line when there's nothing to show.
struct Sparkline: View {
    let values: [Int]
    var color: Color = Theme.muted
    var lineWidth: CGFloat = 1.5

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            Path { path in
                guard let first = pts.first else { return }
                path.move(to: first)
                pts.dropFirst().forEach { path.addLine(to: $0) }
            }
            .stroke(pts.isEmpty ? Theme.faint : color,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }

    private func points(in size: CGSize) -> [CGPoint] {
        guard values.count >= 2, let lo = values.min(), let hi = values.max(), hi > lo else {
            return [CGPoint(x: 0, y: size.height / 2), CGPoint(x: size.width, y: size.height / 2)]
        }
        let span = Double(max(hi - lo, 1))
        return values.enumerated().map { i, v in
            CGPoint(x: size.width * CGFloat(i) / CGFloat(values.count - 1),
                    y: size.height - size.height * CGFloat(Double(v - lo) / span) * 0.9 - size.height * 0.05)
        }
    }
}

/// Soft gray bars shown while a list loads, instead of a blank screen.
struct PlaceholderRows: View {
    var count = 4

    var body: some View {
        ForEach(0..<count, id: \.self) { i in
            darkRow { PlaceholderLine(widthFactor: [0.7, 0.5, 0.62, 0.45][i % 4]) }
        }
    }
}

struct PlaceholderLine: View {
    var widthFactor: CGFloat = 0.6
    @State private var dim = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.cardRaised)
                .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(Theme.cardRaised).frame(width: geo.size.width * widthFactor, height: 10)
                        Capsule().fill(Theme.cardRaised).frame(width: geo.size.width * widthFactor * 0.55, height: 8)
                    }
                }
                .frame(height: 24)
            }
        }
        .opacity(dim ? 0.45 : 0.9)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
        }
        .accessibilityLabel("Loading")
    }
}
