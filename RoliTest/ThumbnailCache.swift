import Foundation

/// Item thumbnail URLs, remembered on disk so each is fetched from Roblox once.
enum ThumbnailCache {
    private static let file = "thumbnails.json"

    static func remember(_ urls: [Int64: String]) {
        guard !urls.isEmpty else { return }
        var all = Disk.load([String: String].self, from: file) ?? [:]
        for (id, url) in urls { all[String(id)] = url }
        Disk.save(all, to: file)
    }

    static func url(for id: Int64) async -> String? {
        if let known = Disk.load([String: String].self, from: file)?[String(id)] { return known }
        let fetched = await RobloxAPI.assetThumbnails([id])
        remember(fetched)
        return fetched[id]
    }
}
