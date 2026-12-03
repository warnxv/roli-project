import Foundation

/// Builds an item's value history from my saved snapshots.
enum ItemHistory {
    struct Point: Identifiable, Equatable {
        let date: Date
        let value: Int
        var id: Date { date }
    }

    struct Source {
        let date: Date
        let values: [String: Int]
    }

    /// All recorded values for the item, oldest first, one point per timestamp,
    /// with the current value appended as the latest point.
    static func series(for id: Int64, sources: [Source], current: Int?, now: Date = Date()) -> [Point] {
        let key = String(id)
        var byDate: [Date: Int] = [:]
        for source in sources {
            if let value = source.values[key] { byDate[source.date] = value }
        }
        if let current { byDate[now] = current }
        return byDate.map { Point(date: $0.key, value: $0.value) }.sorted { $0.date < $1.date }
    }

    /// Merges point lists (later lists win on equal timestamps), oldest first.
    static func merge(_ lists: [[Point]]) -> [Point] {
        var byDate: [Date: Int] = [:]
        for list in lists { for p in list { byDate[p.date] = p.value } }
        return byDate.map { Point(date: $0.key, value: $0.value) }.sorted { $0.date < $1.date }
    }

    /// At most `maxPoints` points, evenly bucketed by time (keeping the last point of each bucket
    /// and always the final point), so long histories stay fast to draw.
    static func downsample(_ points: [Point], maxPoints: Int = 500) -> [Point] {
        guard points.count > maxPoints, let first = points.first?.date, let last = points.last?.date,
              last > first else { return points }
        let span = last.timeIntervalSince(first)
        var buckets: [Int: Point] = [:]
        for p in points {
            let b = min(maxPoints - 1, Int(p.date.timeIntervalSince(first) / span * Double(maxPoints)))
            buckets[b] = p
        }
        return buckets.keys.sorted().map { buckets[$0]! }
    }

    /// Current = now (on the chart: everything recorded up to now); the others look back from now.
    enum Range: String, CaseIterable, Identifiable {
        case current = "Current", day = "Past Day", week = "Past Week", month = "Past Month"
        var id: String { rawValue }

        var seconds: TimeInterval? {
            switch self {
            case .current: return nil
            case .day: return 86_400
            case .week: return 7 * 86_400
            case .month: return 30 * 86_400
            }
        }
    }

    /// The value in force at `date`: the latest point at or before it.
    static func value(at date: Date, in points: [Point]) -> Int? {
        points.last { $0.date <= date }?.value
    }

    /// The value at the start of the range (or the latest value for Current).
    static func value(for range: Range, in points: [Point], now: Date = Date()) -> Int? {
        guard let seconds = range.seconds else { return points.last?.value }
        return value(at: now.addingTimeInterval(-seconds), in: points)
    }

    /// Points inside the range. When earlier points exist, the value in force at the start of the
    /// range is added as a point at the range start, so the line spans the whole window.
    static func window(_ points: [Point], range: Range, now: Date = Date()) -> [Point] {
        guard let seconds = range.seconds else { return points }
        let start = now.addingTimeInterval(-seconds)
        var result = points.filter { $0.date >= start }
        if let before = points.last(where: { $0.date < start }), result.first?.date != start {
            result.insert(Point(date: start, value: before.value), at: 0)
        }
        return result
    }

    static func demandLabel(_ demand: Int) -> String {
        ["Terrible", "Low", "Normal", "High", "Amazing"][safe: demand] ?? "None"
    }

    static func trendLabel(_ trend: Int) -> String {
        ["Lowering", "Unstable", "Stable", "Raising", "Fluctuating"][safe: trend] ?? "None"
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
