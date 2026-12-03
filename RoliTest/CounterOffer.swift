import Foundation

/// One change that moves a trade toward fair.
struct CounterSuggestion: Identifiable, Equatable {
    enum Action: Equatable {
        case removeGive(CatalogItem)
        case addGive(CatalogItem)
        case addGet(CatalogItem)
    }

    let action: Action
    /// My gain as a percent of what I give, after the change.
    let resultPercent: Double

    var id: String {
        switch action {
        case let .removeGive(i): return "rg\(i.id)"
        case let .addGive(i): return "ag\(i.id)"
        case let .addGet(i): return "at\(i.id)"
        }
    }

    var item: CatalogItem {
        switch action {
        case let .removeGive(i), let .addGive(i), let .addGet(i): return i
        }
    }

    var title: String {
        switch action {
        case let .removeGive(i): return "Remove \(i.name) from your side"
        case let .addGive(i): return "Add your \(i.name)"
        case let .addGet(i): return "Ask for their \(i.name)"
        }
    }
}

enum CounterOffer {
    static let maxItemsPerSide = 4

    /// Up to `limit` single changes that bring the trade within 5% (or as close as possible), best first.
    /// - myItems: one entry per copy I own. theirItems: one entry per copy they own, if known.
    static func suggestions(give: [CatalogItem], get: [CatalogItem], myItems: [CatalogItem],
                            theirItems: [CatalogItem]?, limit: Int = 3) -> [CounterSuggestion] {
        let giveTotal = give.reduce(0) { $0 + $1.value }
        let getTotal = get.reduce(0) { $0 + $1.value }
        guard let verdict = TradeVerdict.evaluate(give: giveTotal, get: getTotal), verdict != .fair,
              let current = TradeVerdict.percent(give: giveTotal, get: getTotal) else { return [] }

        func percent(_ g: Int, _ t: Int) -> Double? { TradeVerdict.percent(give: g, get: t) }
        var candidates: [CounterSuggestion] = []
        var seen = Set<String>()
        func consider(_ action: CounterSuggestion.Action, give g: Int, get t: Int) {
            guard let pct = percent(g, t), abs(pct) < abs(current) else { return }
            let suggestion = CounterSuggestion(action: action, resultPercent: pct)
            if seen.insert(suggestion.id).inserted { candidates.append(suggestion) }
        }

        // Remove one of my items from my side.
        for item in give where give.count > 1 {
            consider(.removeGive(item), give: giveTotal - item.value, get: getTotal)
        }
        // Add another item I own (copies not already on my side).
        if give.count < maxItemsPerSide {
            var used = Dictionary(give.map { ($0.id, 1) }, uniquingKeysWith: +)
            for item in myItems {
                if let n = used[item.id], n > 0 { used[item.id] = n - 1; continue }
                consider(.addGive(item), give: giveTotal + item.value, get: getTotal)
            }
        }
        // Ask for one of their items.
        if let theirItems, get.count < maxItemsPerSide {
            let already = Set(get.map(\.id))
            for item in theirItems where !already.contains(item.id) {
                consider(.addGet(item), give: giveTotal, get: getTotal + item.value)
            }
        }

        let fair = TradeVerdict.fairThresholdPercent
        return Array(candidates.sorted {
            let a = (abs($0.resultPercent) <= fair ? 0 : 1, abs($0.resultPercent))
            let b = (abs($1.resultPercent) <= fair ? 0 : 1, abs($1.resultPercent))
            return a < b
        }.prefix(limit))
    }
}
