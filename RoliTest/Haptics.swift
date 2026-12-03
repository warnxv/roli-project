import UIKit

/// Light, quiet haptics used across the app.
enum Haptics {
    /// Tile taps and refresh.
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7) }
    /// The vault's "clunk" (bolts unlocking, door opening).
    static func clunk(_ intensity: CGFloat = 1) { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: intensity) }
}
