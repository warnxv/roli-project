import Foundation

enum ItemSearchSort: String, CaseIterable, Identifiable {
    case value = "Value", demand = "Demand", change = "Recent change"
    var id: String { rawValue }
}

extension CatalogItem {
    /// Name/acronym match (all items when the query is empty), sorted, capped.
    static func searchSorted(_ items: [CatalogItem], query: String, sort: ItemSearchSort,
                             changes: [Int64: Double], limit: Int = 150) -> [CatalogItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var list = q.isEmpty ? items : items.filter {
            $0.name.lowercased().contains(q) || $0.acronym.lowercased() == q
        }
        switch sort {
        case .value:
            list.sort { $0.value > $1.value }
        case .demand:
            list.sort { ($0.demand, $0.value) > ($1.demand, $1.value) }
        case .change:
            if q.isEmpty { list = list.filter { changes[$0.id] != nil } }
            list.sort { (abs(changes[$0.id] ?? 0), $0.value) > (abs(changes[$1.id] ?? 0), $1.value) }
        }
        return Array(list.prefix(limit))
    }
}
