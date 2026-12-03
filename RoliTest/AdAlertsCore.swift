import Foundation

/// Remembers which ads already triggered a notification, so nothing pings twice.
struct AdAlertState: Codable, Equatable {
    var enabled = false
    /// False until the first check, which records current ads silently instead of flooding.
    var seeded = false
    var alerted: [Int64] = []

    static let maxRemembered = 3000
    static let maxNotificationsPerCheck = 3

    /// Matches not alerted before. Marks them (and trims the memory). First run returns nothing.
    mutating func takeNew(_ matches: [AdMatch]) -> [AdMatch] {
        let known = Set(alerted)
        let fresh = matches.filter { !known.contains($0.id) }
        alerted.append(contentsOf: fresh.map(\.id))
        if alerted.count > Self.maxRemembered { alerted.removeFirst(alerted.count - Self.maxRemembered) }
        guard seeded else {
            seeded = true
            return []
        }
        return fresh
    }
}

enum AdAlertStore {
    static let file = "ad_alerts.json"
    static func load() -> AdAlertState { Disk.load(AdAlertState.self, from: file) ?? AdAlertState() }
    static func save(_ state: AdAlertState) { Disk.save(state, to: file) }
}

enum AdAlertText {
    /// "Megzumin wants your Valkyrie Helm · offers 1.2M (+15%)"
    static func body(_ match: AdMatch, names: [Int64: String]) -> String {
        let wanted = match.requestedOwned.map { names[$0] ?? "Item \($0)" }.joined(separator: ", ")
        let pct = String(format: "%+.0f%%", match.percent)
        return "\(match.ad.username) wants your \(wanted) · offers \(ShortFormat.number(match.offerTotal)) (\(pct))"
    }
}
