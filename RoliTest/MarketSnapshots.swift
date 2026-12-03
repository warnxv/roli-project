import Foundation

/// Snapshots of the full Rolimons item list. A new one is kept only when something changed,
/// so the last two always describe the most recent market movement.
struct MarketSnapshot: Codable {
    let takenAt: Date
    /// Rolimons value per asset ID (items with no value are left out).
    let values: [String: Int]
    let names: [String: String]
    let projected: [String]
}

struct MarketMove: Identifiable, Equatable {
    let id: String
    let name: String
    let old: Int
    let new: Int
    var percent: Double { old > 0 ? Double(new - old) / Double(old) * 100 : 0 }
}

enum MarketSnapshots {
    private static let file = "market_snapshots.json"
    private static let maxKept = 20

    static func all() -> [MarketSnapshot] { Disk.load([MarketSnapshot].self, from: file) ?? [] }

    static func snapshot(of cache: RolimonsAPI.Cache) -> MarketSnapshot {
        var values: [String: Int] = [:]
        var names: [String: String] = [:]
        var projected: [String] = []
        for (id, item) in cache.items {
            names[id] = item.name
            if let value = item.value { values[id] = value }
            if item.projected { projected.append(id) }
        }
        return MarketSnapshot(takenAt: cache.fetchedAt, values: values, names: names, projected: projected.sorted())
    }

    /// Saves a snapshot of freshly fetched data if values or projected flags changed.
    static func record(_ cache: RolimonsAPI.Cache) {
        let new = snapshot(of: cache)
        var list = all()
        if let last = list.last, last.values == new.values, last.projected == new.projected { return }
        list.append(new)
        if list.count > maxKept { list.removeFirst(list.count - maxKept) }
        Disk.save(list, to: file)
    }

    /// Biggest value changes between two snapshots, largest move first.
    static func biggestMoves(from old: MarketSnapshot, to new: MarketSnapshot, limit: Int = 25) -> [MarketMove] {
        new.values.compactMap { id, value -> MarketMove? in
            guard let before = old.values[id], before != value else { return nil }
            return MarketMove(id: id, name: new.names[id] ?? id, old: before, new: value)
        }
        .sorted { abs($0.new - $0.old) > abs($1.new - $1.old) }
        .prefix(limit)
        .map { $0 }
    }

    /// Items projected in the new snapshot but not in the old one.
    static func newlyProjected(from old: MarketSnapshot, to new: MarketSnapshot) -> [String] {
        let before = Set(old.projected)
        return new.projected.filter { !before.contains($0) }
    }

    /// Value change per item (percent) from the oldest to the newest saved snapshot within `window`.
    static func recentChanges(_ snapshots: [MarketSnapshot], window: TimeInterval = 7 * 86_400,
                              now: Date = Date()) -> [Int64: Double] {
        let recent = snapshots.filter { now.timeIntervalSince($0.takenAt) <= window }
        guard let oldest = recent.first, let newest = recent.last, recent.count >= 2 else { return [:] }
        var result: [Int64: Double] = [:]
        for (key, value) in newest.values {
            guard let before = oldest.values[key], before > 0, before != value, let id = Int64(key) else { continue }
            result[id] = Double(value - before) / Double(before) * 100
        }
        return result
    }
}
