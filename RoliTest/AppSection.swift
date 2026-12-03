import Foundation

/// The pages reachable from the home menu, in menu order.
enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case inventory = "My Inventory"
    case searchPlayers = "Search Players"
    case tradeCalculator = "Trade Calculator"
    case risk = "Risk"
    case marketPulse = "Market Pulse"
    case tradeAds = "Trade Ads"
    case whatChanged = "What Changed"

    var id: String { rawValue }
    var title: String { rawValue }
}
