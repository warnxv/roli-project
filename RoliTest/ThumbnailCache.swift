import Foundation

/// Item thumbnail URLs, remembered on disk so each is fetched from Roblox once.
enum ThumbnailCache {
    private static let file = "thumbnails.json"

    static func all() -> [Int64: String] {
        let stored = Disk.load([String: String].self, from: file) ?? [:]
        return Dictionary(uniqueKeysWithValues: stored.compactMap { key, url in Int64(key).map { ($0, url) } })
    }

    static func remember(_ urls: [Int64: String]) {
        guard !urls.isEmpty else { return }
        var all = Disk.load([String: String].self, from: file) ?? [:]
        for (id, url) in urls { all[String(id)] = url }
        Disk.save(all, to: file)
    }
}
