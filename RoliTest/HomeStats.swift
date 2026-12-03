import Foundation

/// Numbers for the home hero and list sparklines, from saved snapshots (no network).
enum HomeStats {
    struct Point: Equatable {
        let date: Date
        let value: Int
    }

    /// Change vs the last snapshot at least `period` old (falls back to the oldest snapshot).
    /// nil when there's no earlier snapshot to compare against.
    static func change(history: [Point], current: Int, now: Date = Date(),
                       period: TimeInterval = 86_400) -> (delta: Int, since: Date)? {
        let sorted = history.sorted { $0.date < $1.date }.filter { $0.date < now }
        let cutoff = now.addingTimeInterval(-period)
        guard let base = sorted.last(where: { $0.date <= cutoff }) ?? sorted.first,
              now.timeIntervalSince(base.date) >= 60 else { return nil }
        return (current - base.value, base.date)
    }

    /// Values over the last `days` days (oldest first), starting with the value in force at the
    /// window start, ending with `current`, at most `maxPoints` long.
    static func series(history: [Point], current: Int?, now: Date = Date(),
                       days: Double = 7, maxPoints: Int = 48) -> [Int] {
        let start = now.addingTimeInterval(-days * 86_400)
        let sorted = history.sorted { $0.date < $1.date }
        var values = sorted.filter { $0.date >= start && $0.date <= now }.map(\.value)
        if let before = sorted.last(where: { $0.date < start }) { values.insert(before.value, at: 0) }
        if let current { values.append(current) }
        guard values.count > maxPoints else { return values }
        let step = Double(values.count - 1) / Double(maxPoints - 1)
        return (0..<maxPoints).map { values[Int((Double($0) * step).rounded())] }
    }

    /// Per-item series from snapshots that store values keyed by asset ID string.
    static func itemSeries(_ snapshots: [(date: Date, values: [String: Int])], ids: [Int64],
                           current: [Int64: Int], now: Date = Date(), days: Double = 7) -> [Int64: [Int]] {
        var result: [Int64: [Int]] = [:]
        for id in ids {
            let key = String(id)
            let history = snapshots.compactMap { s in s.values[key].map { Point(date: s.date, value: $0) } }
            result[id] = series(history: history, current: current[id], now: now, days: days, maxPoints: 24)
        }
        return result
    }

    /// Total value of a set of holdings (value per copy × copies).
    static func total(_ holdings: [String: Holding]) -> Int {
        holdings.values.reduce(0) { $0 + $1.value * $1.count }
    }
}

/// Ad matches already shown on the Trade Ad Matches page, so the home row can count new ones.
enum AdMatchSeen {
    private static let file = "ad_matches_seen.json"
    static func load() -> Set<Int64> { Set(Disk.load([Int64].self, from: file) ?? []) }
    static func save(_ ids: Set<Int64>) { Disk.save(Array(ids.sorted().suffix(3000)), to: file) }
}

extension RolimonsMarket {
    /// Ads already on disk (recent feed + item pages), no network.
    static func cachedAds(for assetIds: [Int64]) -> [TradeAd] {
        var byId: [Int64: TradeAd] = [:]
        let files = ["rolimons_ads.json"] + assetIds.map { "rolimons_itemads_\($0).json" }
        for file in files {
            for ad in Disk.load(Cached<TradeAd>.self, from: file)?.entries ?? [] { byId[ad.id] = ad }
        }
        return Array(byId.values)
    }
}

extension ShortFormat {
    /// "2h ago", or "just now".
    static func agoPhrase(_ date: Date, now: Date = Date()) -> String {
        let short = ago(date, now: now)
        return short == "now" ? "just now" : "\(short) ago"
    }
}
