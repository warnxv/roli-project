import Foundation

/// The pages reachable from the home screen, in tile order.
enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case inventory = "My Inventory"
    case tradeCalculator = "Trade Calculator"
    case risk = "Risk"
    case marketPulse = "Market Pulse"
    case tradeAds = "Trade Ads"
    case whatChanged = "What Changed"

    var id: String { rawValue }
    var title: String { rawValue }

    /// SF Symbol for the home tile.
    var symbol: String {
        switch self {
        case .inventory: return "shippingbox"
        case .tradeCalculator: return "arrow.left.arrow.right"
        case .risk: return "exclamationmark.shield"
        case .marketPulse: return "waveform.path.ecg"
        case .tradeAds: return "megaphone"
        case .whatChanged: return "clock.arrow.circlepath"
        }
    }
}
