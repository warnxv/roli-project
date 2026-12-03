import Foundation

/// Rolimons' public item details, cached on disk because the endpoint is rate limited.
enum RolimonsAPI {
    struct Item: Codable {
        let name: String
        let acronym: String
        let rap: Int
        /// Rolimons value, or nil when the item has no value (Rolimons sends -1).
        let value: Int?
        /// -1 none, 0 terrible, 1 low, 2 normal, 3 high, 4 amazing
        let demand: Int
        /// -1 none, 0 lowering, 1 unstable, 2 stable, 3 raising, 4 fluctuating
        let trend: Int
        let projected: Bool
        let hyped: Bool
        let rare: Bool
    }

    struct Cache: Codable {
        let fetchedAt: Date
        let items: [String: Item]   // keyed by asset ID
    }

    /// One field of an item array: Rolimons mixes strings, numbers and nulls.
    private enum Field: Decodable {
        case number(Double), text(String), null

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if c.decodeNil() { self = .null }
            else if let n = try? c.decode(Double.self) { self = .number(n) }
            else if let s = try? c.decode(String.self) { self = .text(s) }
            else { self = .null }
        }

        var int: Int? { if case let .number(n) = self { return Int(n) } else { return nil } }
        var string: String? { if case let .text(s) = self { return s } else { return nil } }
    }

    private struct Response: Decodable {
        let success: Bool
        let items: [String: [Field]]
    }

    private static let cacheFile = "rolimons_items.json"

    /// Returns cached data when younger than `maxAge`, otherwise fetches fresh data.
    /// If fetching fails but an older cache exists, the older cache is returned.
    static func items(maxAge: TimeInterval) async throws -> Cache {
        let cached: Cache? = Disk.load(Cache.self, from: cacheFile)
        if let cached, Date().timeIntervalSince(cached.fetchedAt) < maxAge { return cached }
        do {
            let fresh = try await fetch()
            Disk.save(fresh, to: cacheFile)
            MarketSnapshots.record(fresh)
            return fresh
        } catch {
            if let cached { return cached }
            throw error
        }
    }

    /// The cached list if there is one (any age), otherwise a single fetch.
    static func cachedOrFetch() async throws -> Cache {
        try await items(maxAge: .greatestFiniteMagnitude)
    }

    private static func fetch() async throws -> Cache {
        let url = URL(string: "https://api.rolimons.com/items/v2/itemdetails")!
        let response = try await HTTP.get(url, as: Response.self)
        guard response.success else { throw APIError.badResponse("Rolimons reported an error.") }
        // Item array layout: [name, acronym, rap, value, default_value, demand, trend, projected, hyped, rare]
        var items: [String: Item] = [:]
        for (id, fields) in response.items where fields.count >= 4 {
            func int(_ i: Int) -> Int { i < fields.count ? (fields[i].int ?? -1) : -1 }
            let value = int(3)
            items[id] = Item(
                name: (fields[0].string ?? "").trimmingCharacters(in: .whitespaces),
                acronym: fields.count > 1 ? (fields[1].string ?? "") : "",
                rap: max(int(2), 0),
                value: value > 0 ? value : nil,
                demand: int(5),
                trend: int(6),
                projected: int(7) == 1,
                hyped: int(8) == 1,
                rare: int(9) == 1
            )
        }
        return Cache(fetchedAt: Date(), items: items)
    }
}
