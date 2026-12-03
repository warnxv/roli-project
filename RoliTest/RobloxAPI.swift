import Foundation

/// Roblox's public, no-login endpoints.
enum RobloxAPI {
    struct User: Decodable {
        let id: Int64
        let name: String
        let displayName: String
    }

    struct Collectible: Decodable {
        let userAssetId: Int64
        let assetId: Int64
        let name: String
        let recentAveragePrice: Int?
    }

    enum CollectiblesResult {
        case items([Collectible])
        case privateInventory
    }

    private struct CollectiblesPage: Decodable {
        let nextPageCursor: String?
        let data: [Collectible]
    }

    private struct ThumbnailResponse: Decodable {
        struct Entry: Decodable {
            let targetId: Int64
            let state: String?
            let imageUrl: String?
        }
        let data: [Entry]
    }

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

    /// User ID for an exact username, or nil if no such player exists.
    static func userId(forUsername username: String) async throws -> Int64? {
        let url = URL(string: "https://users.roblox.com/v1/usernames/users")!
        let response = try await HTTP.post(url, body: UsernameLookup(usernames: [username], excludeBannedUsers: false),
                                           as: UsernameResponse.self)
        return response.data.first?.id
    }

    static func user(_ userId: Int64) async throws -> User {
        try await HTTP.get(URL(string: "https://users.roblox.com/v1/users/\(userId)")!, as: User.self)
    }

    /// Headshot image URL, or nil if it can't be fetched (never fatal).
    static func headshotURL(_ userId: Int64) async -> String? {
        let url = URL(string: "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=\(userId)&size=150x150&format=Png&isCircular=false")!
        let response = try? await HTTP.get(url, as: ThumbnailResponse.self)
        return response?.data.first?.imageUrl
    }

    /// Every limited the user owns (one entry per copy), following pagination.
    static func collectibles(_ userId: Int64) async throws -> CollectiblesResult {
        var all: [Collectible] = []
        var cursor: String?
        repeat {
            var components = URLComponents(string: "https://inventory.roblox.com/v1/users/\(userId)/assets/collectibles")!
            components.queryItems = [
                URLQueryItem(name: "sortOrder", value: "Asc"),
                URLQueryItem(name: "limit", value: "100"),
            ]
            if let cursor { components.queryItems?.append(URLQueryItem(name: "cursor", value: cursor)) }
            let url = components.url!

            let (data, status) = try await HTTP.data(from: url)
            // Roblox answers 403 when the inventory is hidden.
            if status == 403 { return .privateInventory }
            guard (200..<300).contains(status) else { throw APIError.http(status: status, url: url) }
            let page: CollectiblesPage
            do {
                page = try JSONDecoder().decode(CollectiblesPage.self, from: data)
            } catch {
                throw APIError.badResponse("Unexpected inventory response: \(error.localizedDescription)")
            }
            all.append(contentsOf: page.data)
            cursor = page.nextPageCursor
        } while cursor != nil && !(cursor?.isEmpty ?? true)
        return .items(all)
    }

    /// Item thumbnail URLs keyed by asset ID. Missing thumbnails are simply absent (never fatal).
    static func assetThumbnails(_ assetIds: [Int64]) async -> [Int64: String] {
        var result: [Int64: String] = [:]
        let unique = Array(Set(assetIds))
        for start in stride(from: 0, to: unique.count, by: 100) {
            let batch = unique[start..<min(start + 100, unique.count)]
            let ids = batch.map(String.init).joined(separator: ",")
            guard let url = URL(string: "https://thumbnails.roblox.com/v1/assets?assetIds=\(ids)&returnPolicy=PlaceHolder&size=150x150&format=Png&isCircular=false"),
                  let response = try? await HTTP.get(url, as: ThumbnailResponse.self) else { continue }
            for entry in response.data {
                if let image = entry.imageUrl, !image.isEmpty { result[entry.targetId] = image }
            }
        }
        return result
    }
}
