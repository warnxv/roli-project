import Foundation

/// Decides whether an owned collectible is still a tradable limited.
///
/// Roblox's collectibles endpoint still returns classic faces that were migrated to Dynamic Head
/// bundles (e.g. Red Goof). The old face asset is no longer limited: the tradable item is the bundle.
/// The catalog details endpoint tells them apart, but it is heavily rate limited, so results are
/// cached on disk and items whose status is unknown are kept.
enum LimitedStatus {
    private struct Entry: Codable {
        let isLimited: Bool
        let checkedAt: Date
    }

    private static let file = "limited_status.json"
    private static let maxAge: TimeInterval = 7 * 24 * 60 * 60

    private struct Details: Decodable {
        let IsLimited: Bool?
        let IsLimitedUnique: Bool?
        let CollectibleItemId: String?
    }

    /// Asset IDs that Roblox reports as no longer limited. Unknown items are never included.
    static func nonLimitedAssets(among assetIds: [Int64]) async -> Set<Int64> {
        var cache = Disk.load([String: Entry].self, from: file) ?? [:]
        let now = Date()
        var rateLimited = false

        for id in assetIds {
            let key = String(id)
            if let entry = cache[key], now.timeIntervalSince(entry.checkedAt) < maxAge { continue }
            if rateLimited { continue }   // try again on a later load

            let url = URL(string: "https://economy.roblox.com/v2/assets/\(id)/details")!
            guard let response = try? await HTTP.data(from: url) else { continue }
            let (data, status) = response
            if status == 429 { rateLimited = true; continue }
            guard status == 200, let details = try? JSONDecoder().decode(Details.self, from: data) else { continue }

            let limited = (details.IsLimited ?? false)
                || (details.IsLimitedUnique ?? false)
                || details.CollectibleItemId != nil
            cache[key] = Entry(isLimited: limited, checkedAt: now)
        }

        Disk.save(cache, to: file)
        return Set(assetIds.filter { cache[String($0)]?.isLimited == false })
    }
}
