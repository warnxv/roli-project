import Foundation

enum Config {
    /// The Roblox account this personal tracker follows.
    static let robloxUserId: Int64 = 3189935095

    /// Cached inventory data younger than this is shown without re-fetching.
    static let cacheMaxAge: TimeInterval = 5 * 60

    /// Even a manual refresh reuses Rolimons data younger than this (their API is rate limited).
    static let rolimonsMinRefetchInterval: TimeInterval = 60
}
