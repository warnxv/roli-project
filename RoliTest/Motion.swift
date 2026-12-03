import SwiftUI

/// Shared animation timings: short, eased, never bouncy.
enum Motion {
    static let standard = Animation.easeOut(duration: 0.25)
}

extension View {
    /// Fades the content in once when the screen appears (pairs with the system push).
    func fadeInOnAppear() -> some View { modifier(FadeIn()) }

    /// Cross-fades a value-driven view (numbers, arrows) when the value changes.
    func valueFade<V: Hashable>(_ value: V) -> some View {
        id(value).transition(.opacity.animation(Motion.standard))
    }
}

private struct FadeIn: ViewModifier {
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(Motion.standard) { shown = true } }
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
