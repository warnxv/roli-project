import Foundation

struct RiskWarning: Identifiable, Equatable {
    enum Kind: String {
        case projected, terribleDemand, lowDemand, fallingTrend, valueDropped, rare
    }

    let itemId: Int64
    let itemName: String
    let kind: Kind
    let message: String

    var id: String { "\(itemId)-\(kind.rawValue)" }
    /// Severe warnings make the overall label Avoid on their own.
    var isSevere: Bool { kind == .projected || kind == .terribleDemand }
}

enum RiskLevel: String {
    case safe = "Safe", caution = "Caution", avoid = "Avoid"
}

enum RiskAnalyzer {
    /// One past reading of my inventory values (asset ID string -> value), from my snapshots.
    struct ValueHistoryPoint {
        let date: Date
        let values: [String: Int]
    }

    static let dropWindow: TimeInterval = 30 * 24 * 60 * 60

    /// Warnings for each distinct item (adding the same item twice warns once).
    static func warnings(for items: [CatalogItem], history: [ValueHistoryPoint], now: Date = Date()) -> [RiskWarning] {
        var seen = Set<Int64>()
        var result: [RiskWarning] = []
        let recent = history.filter { now.timeIntervalSince($0.date) <= dropWindow }

        for item in items where seen.insert(item.id).inserted {
            func add(_ kind: RiskWarning.Kind, _ message: String) {
                result.append(RiskWarning(itemId: item.id, itemName: item.name, kind: kind, message: message))
            }
            if item.projected { add(.projected, "Projected: RAP is inflated above what it really sells for.") }
            if item.demand == 0 { add(.terribleDemand, "Terrible demand: very hard to trade away.") }
            if item.demand == 1 { add(.lowDemand, "Low demand: may be slow to trade away.") }
            if item.trend == 0 { add(.fallingTrend, "Falling trend: Rolimons marks its value as lowering.") }

            let key = String(item.id)
            if let peak = recent.compactMap({ point in point.values[key].map { (point.date, $0) } })
                .max(by: { $0.1 < $1.1 }), peak.1 > item.value {
                let date = peak.0.formatted(date: .abbreviated, time: .omitted)
                add(.valueDropped, "Value dropped: \(peak.1.formatted()) on \(date), now \(item.value.formatted()).")
            }

            if item.rare { add(.rare, "Rare: few copies exist, so it's harder to price and resell.") }
        }
        return result
    }

    /// Avoid on any severe warning or 3+ warnings, Caution on any warning, otherwise Safe.
    static func level(items: [CatalogItem], warnings: [RiskWarning]) -> RiskLevel? {
        guard !items.isEmpty else { return nil }
        if warnings.contains(where: \.isSevere) || warnings.count >= 3 { return .avoid }
        return warnings.isEmpty ? .safe : .caution
    }
}
