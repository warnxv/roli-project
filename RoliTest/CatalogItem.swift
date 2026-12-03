import Foundation

/// One Rolimons item, as used by the Trade Calculator and Risk pickers.
struct CatalogItem: Identifiable, Hashable {
    let id: Int64
    let name: String
    let acronym: String
    /// Rolimons value, or RAP when the item has no value.
    let value: Int
    let rap: Int
    let hasValue: Bool
    let demand: Int
    let trend: Int
    let projected: Bool
    let hyped: Bool
    let rare: Bool
}

/// An item placed on a trade side or risk list (the same item can be added more than once).
struct PickedItem: Identifiable {
    let id = UUID()
    let item: CatalogItem
}

extension Array where Element == PickedItem {
    var totalValue: Int { reduce(0) { $0 + $1.item.value } }
    var totalRAP: Int { reduce(0) { $0 + $1.item.rap } }
}

extension CatalogItem {
    /// All Rolimons items, highest value first.
    static func all(from cache: RolimonsAPI.Cache) -> [CatalogItem] {
        cache.items.compactMap { key, item in
            guard let id = Int64(key) else { return nil }
            return CatalogItem(
                id: id,
                name: item.name,
                acronym: item.acronym,
                value: item.value ?? item.rap,
                rap: item.rap,
                hasValue: item.value != nil,
                demand: item.demand,
                trend: item.trend,
                projected: item.projected,
                hyped: item.hyped,
                rare: item.rare
            )
        }
        .sorted { ($0.value, $1.name) > ($1.value, $0.name) }
    }

    /// Up to 50 items whose name contains the query, or whose acronym matches it exactly.
    static func search(_ items: [CatalogItem], query: String) -> [CatalogItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return Array(items.prefix(50)) }
        return Array(items.filter {
            $0.name.lowercased().contains(q) || $0.acronym.lowercased() == q
        }.prefix(50))
    }
}

extension CatalogItem {
    /// An item from my inventory: Rolimons details when Rolimons lists it, otherwise the inventory's own numbers.
    static func owned(assetId: Int64, name: String, value: Int, rap: Int, lookup: [Int64: CatalogItem]) -> CatalogItem {
        if let known = lookup[assetId] { return known }
        return CatalogItem(id: assetId, name: name, acronym: "", value: value, rap: rap, hasValue: false,
                           demand: -1, trend: -1, projected: false, hyped: false, rare: false)
    }
}
