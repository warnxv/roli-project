import Foundation

/// Value and RAP history embedded in a Rolimons item page (rolimons.com/item/{id}).
/// There is no API for it, so the page is fetched only when an item's history is opened,
/// and the parsed result is cached on disk for an hour.
struct RolimonsItemHistory: Codable {
    let fetchedAt: Date
    /// Rolimons value changes as [timestamp, new value].
    let values: [[Int]]
    /// RAP samples as [timestamp, rap].
    let raps: [[Int]]

    var valuePoints: [ItemHistory.Point] { values.map { .init(date: Date(timeIntervalSince1970: TimeInterval($0[0])), value: $0[1]) } }
    var rapPoints: [ItemHistory.Point] { raps.map { .init(date: Date(timeIntervalSince1970: TimeInterval($0[0])), value: $0[1]) } }

    static let maxAge: TimeInterval = 60 * 60

    private static func file(_ id: Int64) -> String { "rolimons_history_\(id).json" }

    /// Cached history of any age, without touching the network.
    static func cached(_ id: Int64) -> RolimonsItemHistory? {
        Disk.load(RolimonsItemHistory.self, from: file(id))
    }

    /// Cached history if under an hour old, otherwise fetches and parses the item page.
    static func load(_ id: Int64) async throws -> RolimonsItemHistory {
        if let cached = cached(id), Date().timeIntervalSince(cached.fetchedAt) < maxAge { return cached }
        var request = URLRequest(url: URL(string: "https://www.rolimons.com/item/\(id)")!)
        request.timeoutInterval = 30
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1",
                         forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw APIError.http(status: status, url: request.url!) }
        guard let html = String(data: data, encoding: .utf8), let parsed = parse(html: html) else {
            throw APIError.badResponse("Couldn't find history data on the Rolimons item page.")
        }
        Disk.save(parsed, to: file(id))
        return parsed
    }

    /// Parses `var history_data = {...}` (RAP over time) and `var value_changes = [...]` (type 1 = value).
    static func parse(html: String, now: Date = Date()) -> RolimonsItemHistory? {
        guard let historyData = PageData.jsonVariable("history_data", in: html),
              let history = try? JSONSerialization.jsonObject(with: historyData) as? [String: Any],
              let timestamps = history["timestamp"] as? [NSNumber],
              let raps = history["rap"] as? [Any] else { return nil }

        var rapPairs: [[Int]] = []
        rapPairs.reserveCapacity(timestamps.count)
        for (i, ts) in timestamps.enumerated() where i < raps.count {
            if let rap = raps[i] as? NSNumber { rapPairs.append([ts.intValue, rap.intValue]) }
        }

        var valuePairs: [[Int]] = []
        if let changesData = PageData.jsonVariable("value_changes", in: html),
           let changes = try? JSONSerialization.jsonObject(with: changesData) as? [[Any]] {
            for change in changes where change.count >= 4 {
                guard (change[1] as? NSNumber)?.intValue == 1,
                      let ts = change[0] as? NSNumber, let value = change[3] as? NSNumber else { continue }
                valuePairs.append([ts.intValue, value.intValue])
            }
        }
        return RolimonsItemHistory(fetchedAt: now,
                                   values: valuePairs.sorted { $0[0] < $1[0] },
                                   raps: rapPairs.sorted { $0[0] < $1[0] })
    }
}
