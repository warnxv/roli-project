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

    enum Range: String, CaseIterable, Identifiable {
        case day = "Day", week = "Week", month = "Month", all = "All Time"
        var id: String { rawValue }

        var seconds: TimeInterval? {
            switch self {
            case .day: return 86_400
            case .week: return 7 * 86_400
            case .month: return 30 * 86_400
            case .all: return nil
            }
        }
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
