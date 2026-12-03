import Foundation

enum TradeVerdict: String {
    case win = "Win", fair = "Fair", lose = "Lose"

    static let fairThresholdPercent = 5.0

    /// Value difference as a percentage of what you give (nil when giving nothing).
    static func percent(give: Int, get: Int) -> Double? {
        guard give > 0 else { return nil }
        return Double(get - give) / Double(give) * 100
    }

    /// Fair when the value difference is within 5% of what you give.
    static func evaluate(give: Int, get: Int) -> TradeVerdict? {
        if give == 0 && get == 0 { return nil }
        guard let pct = percent(give: give, get: get) else { return .win }
        if abs(pct) <= fairThresholdPercent { return .fair }
        return pct > 0 ? .win : .lose
    }
}
