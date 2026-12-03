import Foundation

enum FinderMode: String, CaseIterable, Identifiable {
    case upgrade = "Upgrade", downgrade = "Downgrade", any = "Any"
    var id: String { rawValue }
}

enum FinderTarget: String, CaseIterable, Identifiable {
    case fair = "Fair", smallWin = "Small win", bigWin = "Big win"
    var id: String { rawValue }

    /// Acceptable range for my gain, in percent of what I give.
    var range: ClosedRange<Double> {
        switch self {
        case .fair: return -5...5
        case .smallWin: return 5...12
        case .bigWin: return 15...30
        }
    }
    var aim: Double { (range.lowerBound + range.upperBound) / 2 }
}

struct FinderRecommendation: Identifiable, Equatable {
    let item: CatalogItem
    let score: Double
    let tags: [String]
    var id: Int64 { item.id }
}

enum TradeFinder {
    static let maxItemsPerSide = 4

    enum Status: Equatable {
        case empty
        case needMore(Int)          // value still needed to reach the target range
        case onTarget(Double)       // my gain %
        case overpaying(Double)     // they overpay beyond the target range, %
    }

    static func status(give: Int, get: Int, target: FinderTarget) -> Status {
        guard give > 0 else { return .empty }
        let pct = Double(get - give) / Double(give) * 100
        if pct < target.range.lowerBound {
            let needed = Double(give) * (1 + target.range.lowerBound / 100) - Double(get)
            return .needMore(max(1, Int(needed.rounded())))
        }
        if pct > target.range.upperBound { return .overpaying(pct - target.range.upperBound) }
        return .onTarget(pct)
    }

    /// Value still wanted on my "get" side to hit the middle of the target range.
    static func gap(give: Int, get: Int, target: FinderTarget) -> Int {
        Int((Double(give) * (1 + target.aim / 100)).rounded()) - get
    }

    /// Items that fill the remaining gap, best first.
    /// - recentChange: recent value change in percent per asset ID (from my market snapshots).
    static func recommendations(give: [CatalogItem], get: [CatalogItem], pool: [CatalogItem],
                                mode: FinderMode, target: FinderTarget,
                                recentChange: [Int64: Double], limit: Int = 15) -> [FinderRecommendation] {
        let giveTotal = give.reduce(0) { $0 + $1.value }
        let getTotal = get.reduce(0) { $0 + $1.value }
        let slots = maxItemsPerSide - get.count
        let remaining = gap(give: giveTotal, get: getTotal, target: target)
        guard giveTotal > 0, slots > 0, remaining > 0 else { return [] }

        let maxGive = give.map(\.value).max() ?? 0
        let excluded = Set(give.map(\.id)).union(get.map(\.id))
        var seen = Set<Int64>()

        let scored: [FinderRecommendation] = pool.compactMap { item -> FinderRecommendation? in
            guard seen.insert(item.id).inserted, !excluded.contains(item.id),
                  item.value > 0, !item.projected else { return nil }
            switch mode {
            case .upgrade where item.value <= maxGive: return nil
            case .downgrade where item.value >= maxGive: return nil
            default: break
            }
            let v = Double(item.value), g = Double(remaining)
            guard v <= g * 1.15 else { return nil }   // would overshoot the target

            let fit: Double
            if slots == 1 {
                fit = 1 - min(1, abs(g - v) / g)
                guard fit >= 0.5 else { return nil }
            } else {
                fit = min(1, v / g)
            }
            let demand = Double(max(item.demand, 0)) / 4
            let trend: Double
            switch item.trend {
            case 3: trend = 1
            case 2: trend = 0.6
            case 1, 4: trend = 0.2
            case 0: trend = -1
            default: trend = 0.3
            }
            let change = recentChange[item.id] ?? 0
            let rising = max(0, min(1, change / 10))
            let score = fit * 3 + demand * 1.5 + trend + rising

            var tags: [String] = []
            if abs(g - v) <= g * 0.1 { tags.append("Fills gap") }
            if item.trend == 3 || change > 0 { tags.append("Rising") }
            if item.demand >= 3 { tags.append("Good demand") }
            if item.hasValue && Double(item.rap) > v * 1.15 { tags.append("Undervalued") }
            return FinderRecommendation(item: item, score: score, tags: tags)
        }
        return Array(scored.sorted { ($0.score, $0.item.value) > ($1.score, $1.item.value) }.prefix(limit))
    }

    /// Ads that offer something I want and request something I'd give.
    static func matchingAds(_ ads: [TradeAd], give: Set<Int64>, get: Set<Int64>) -> [TradeAd] {
        ads.filter { ad in
            !give.isDisjoint(with: ad.request.items) && !get.isDisjoint(with: ad.offer.items)
        }
    }
}
