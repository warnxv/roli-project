import Foundation

/// Another player's limiteds, loaded by username.
///
/// Player Search (removed earlier) loaded other inventories through the full My Inventory pipeline:
/// no retry on Roblox 429s, and a per-item limited-status lookup on an endpoint that rate limits after
/// a couple of calls. This loader does neither: it only reads the collectibles pages (with retries)
/// and never calls the limited-status endpoint.
struct PlayerInventory: Codable, Equatable {
    let fetchedAt: Date
    let userId: Int64
    let username: String
    /// Copies owned per asset ID.
    let counts: [Int64: Int]

    var assetIds: Set<Int64> { Set(counts.keys) }
}

enum PlayerInventoryResult: Equatable {
    case loaded(PlayerInventory)
    case notFound
    case privateInventory
    case rateLimited
    case failed(String)

    /// Short message for the screen, nil when loaded.
    var message: String? {
        switch self {
        case .loaded: return nil
        case .notFound: return "No player with that username."
        case .privateInventory: return "Their inventory is private."
        case .rateLimited: return "Roblox is rate limiting requests. Try again in a minute."
        case let .failed(reason): return "Couldn't load their inventory: \(reason)"
        }
    }
}

enum PlayerInventoryLoader {
    static let cacheAge: TimeInterval = 10 * 60
    private static let file = "player_inventories.json"

    private struct UsernameLookup: Encodable {
        let usernames: [String]
        let excludeBannedUsers: Bool
    }

    private struct UsernameResponse: Decodable {
        struct Entry: Decodable {
            let id: Int64
            let name: String
        }
        let data: [Entry]
    }

    private struct Page: Decodable {
        struct Entry: Decodable { let assetId: Int64 }
        let nextPageCursor: String?
        let data: [Entry]
    }

    /// Never throws: every failure becomes a result with a short message.
    static func load(username raw: String, force: Bool = false) async -> PlayerInventoryResult {
        let username = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty else { return .notFound }
        let key = username.lowercased()

        var cache = Disk.load([String: PlayerInventory].self, from: file) ?? [:]
        if !force, let hit = cache[key], Date().timeIntervalSince(hit.fetchedAt) < cacheAge { return .loaded(hit) }

        do {
            let lookup = try await HTTP.post(
                URL(string: "https://users.roblox.com/v1/usernames/users")!,
                body: UsernameLookup(usernames: [username], excludeBannedUsers: false),
                as: UsernameResponse.self)
            guard let user = lookup.data.first else { return .notFound }

            var counts: [Int64: Int] = [:]
            var cursor: String?
            var pages = 0
            repeat {
                var components = URLComponents(string: "https://inventory.roblox.com/v1/users/\(user.id)/assets/collectibles")!
                components.queryItems = [URLQueryItem(name: "sortOrder", value: "Asc"),
                                         URLQueryItem(name: "limit", value: "100")]
                if let cursor { components.queryItems?.append(URLQueryItem(name: "cursor", value: cursor)) }
                let (data, status) = try await HTTP.dataRetrying(from: components.url!)
                if status == 403 { return .privateInventory }
                if status == 429 { return .rateLimited }
                guard (200..<300).contains(status) else { return .failed("HTTP \(status)") }
                guard let page = try? JSONDecoder().decode(Page.self, from: data) else { return .failed("unexpected response") }
                for entry in page.data { counts[entry.assetId, default: 0] += 1 }
                cursor = page.nextPageCursor.flatMap { $0.isEmpty ? nil : $0 }
                pages += 1
            } while cursor != nil && pages < 100

            let inventory = PlayerInventory(fetchedAt: Date(), userId: user.id, username: user.name, counts: counts)
            cache[key] = inventory
            cache = cache.filter { Date().timeIntervalSince($0.value.fetchedAt) < cacheAge }
            Disk.save(cache, to: file)
            return .loaded(inventory)
        } catch let APIError.http(status, _) where status == 429 {
            return .rateLimited
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
