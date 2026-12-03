import Foundation

/// Any JSON value, for Rolimons' mixed-type arrays.
enum JSONValue: Decodable {
    case number(Double), string(String), bool(Bool), array([JSONValue]), object([String: JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSONValue].self) { self = .object(o) }
        else { self = .null }
    }

    var int: Int? { if case let .number(n) = self { return Int(n) } else { return nil } }
    var int64: Int64? { if case let .number(n) = self { return Int64(n) } else { return nil } }
    var string: String? { if case let .string(s) = self { return s } else { return nil } }
    var array: [JSONValue]? { if case let .array(a) = self { return a } else { return nil } }
    var object: [String: JSONValue]? { if case let .object(o) = self { return o } else { return nil } }
}

struct TradeAd: Codable, Identifiable, Equatable {
    struct Side: Codable, Equatable {
        var items: [Int64]
        var robux: Int
        var tags: [Int]
    }

    let id: Int64
    let postedAt: Date
    let userId: Int64
    let username: String
    let offer: Side
    let request: Side

    /// Rolimons request tag IDs.
    static let tagNames: [Int: String] = [
        1: "Any", 2: "Demand", 3: "Rares", 4: "Robux", 5: "Upgrade",
        6: "Downgrade", 7: "RAP", 8: "Wishlist", 9: "Projecteds", 10: "Adds",
    ]

    func requests(_ assetId: Int64) -> Bool { request.items.contains(assetId) }

    /// Value of each side (items at their Rolimons value, plus robux).
    static func total(_ side: Side, values: [Int64: Int]) -> Int {
        side.items.reduce(side.robux) { $0 + (values[$1] ?? 0) }
    }

    /// How much better the ad is for whoever accepts it: what they get (the offer) against
    /// what they give (the request), in percent. Nil when the request has no value.
    static func percentForTaker(offer: Int, request: Int) -> Double? {
        guard request > 0, offer > 0 else { return nil }
        return Double(offer - request) / Double(request) * 100
    }

    func involves(_ owned: Set<Int64>) -> Bool {
        offer.items.contains(where: owned.contains) || request.items.contains(where: owned.contains)
    }
}

struct MarketActivity: Codable, Identifiable, Equatable {
    /// Rolimons activity type: 0 = price update, 1 = sale (RAP update).
    let kind: Int
    let date: Date
    let assetId: Int64
    let amount: Int

    var id: String { "\(assetId)-\(kind)-\(Int(date.timeIntervalSince1970))" }
    var label: String { kind == 1 ? "Sold, RAP now" : "Price" }
}

enum RolimonsMarket {
    private struct AdsResponse: Decodable {
        let success: Bool
        let trade_ads: [[JSONValue]]
    }

    private struct ActivityResponse: Decodable {
        let success: Bool
        let activities: [[JSONValue]]
    }

    struct Cached<T: Codable>: Codable {
        let fetchedAt: Date
        let entries: [T]
    }

    // MARK: Parsing

    static func parseAd(_ fields: [JSONValue]) -> TradeAd? {
        guard fields.count >= 6, let id = fields[0].int64, let time = fields[1].int else { return nil }
        func side(_ value: JSONValue) -> TradeAd.Side {
            let o = value.object ?? [:]
            return TradeAd.Side(
                items: (o["items"]?.array ?? []).compactMap(\.int64),
                robux: o["robux"]?.int ?? 0,
                tags: (o["tags"]?.array ?? []).compactMap(\.int)
            )
        }
        return TradeAd(id: id,
                       postedAt: Date(timeIntervalSince1970: TimeInterval(time)),
                       userId: fields[2].int64 ?? 0,
                       username: fields[3].string ?? "?",
                       offer: side(fields[4]),
                       request: side(fields[5]))
    }

    static func parseActivity(_ fields: [JSONValue]) -> MarketActivity? {
        guard fields.count >= 4, let time = fields[0].int, let kind = fields[1].int,
              let asset = fields[2].int64, let amount = fields[3].int else { return nil }
        return MarketActivity(kind: kind, date: Date(timeIntervalSince1970: TimeInterval(time)), assetId: asset, amount: amount)
    }

    // MARK: Cached fetching

    /// Recent trade ads, newest first. Cached on disk for `maxAge`.
    static func recentAds(maxAge: TimeInterval) async throws -> Cached<TradeAd> {
        try await cached("rolimons_ads.json", maxAge: maxAge) {
            let r = try await HTTP.get(URL(string: "https://api.rolimons.com/tradeads/v1/getrecentads")!, as: AdsResponse.self)
            guard r.success else { throw APIError.badResponse("Rolimons reported an error.") }
            return r.trade_ads.compactMap(parseAd).sorted { $0.postedAt > $1.postedAt }
        }
    }

    /// Recent market activity, newest first. Cached on disk for `maxAge`.
    static func recentActivity(maxAge: TimeInterval) async throws -> Cached<MarketActivity> {
        try await cached("rolimons_activity.json", maxAge: maxAge) {
            let r = try await HTTP.get(URL(string: "https://api.rolimons.com/market/v1/dealactivity")!, as: ActivityResponse.self)
            guard r.success else { throw APIError.badResponse("Rolimons reported an error.") }
            return r.activities.compactMap(parseActivity).sorted { $0.date > $1.date }
        }
    }

    /// Returns the cache when fresh enough; otherwise fetches. Falls back to an older cache if the fetch fails.
    private static func cached<T: Codable>(_ file: String, maxAge: TimeInterval,
                                           fetch: () async throws -> [T]) async throws -> Cached<T> {
        let existing: Cached<T>? = Disk.load(Cached<T>.self, from: file)
        if let existing, Date().timeIntervalSince(existing.fetchedAt) < maxAge { return existing }
        do {
            let fresh = Cached(fetchedAt: Date(), entries: try await fetch())
            Disk.save(fresh, to: file)
            return fresh
        } catch {
            if let existing { return existing }
            throw error
        }
    }
}

enum ShortFormat {
    /// "now", "45s", "3m", "2h", "5d".
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 10 { return "now" }
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return "\(seconds / 60)m" }
        if seconds < 86400 { return "\(seconds / 3600)h" }
        return "\(seconds / 86400)d"
    }

    /// 950, 12.5K, 1.2M, 110M.
    static func number(_ value: Int) -> String {
        let v = Double(value)
        func trim(_ x: Double) -> String {
            x >= 100 ? String(Int(x.rounded())) : String(format: "%.1f", x).replacingOccurrences(of: ".0", with: "")
        }
        if abs(v) >= 1_000_000 { return trim(v / 1_000_000) + "M" }
        if abs(v) >= 1_000 { return trim(v / 1_000) + "K" }
        return String(value)
    }
}

extension RolimonsMarket {
    /// Ads on an item's Rolimons trades page (rolimons.com/itemtrades/{id}). They stay there long after
    /// dropping off the 3-minute recent feed. Cached per item; Rolimons asks for light use, so callers
    /// should keep `maxAge` generous and space out requests.
    static func itemPageAds(_ assetId: Int64, maxAge: TimeInterval) async throws -> Cached<TradeAd> {
        try await cached("rolimons_itemads_\(assetId).json", maxAge: maxAge) {
            var request = URLRequest(url: URL(string: "https://www.rolimons.com/itemtrades/\(assetId)")!)
            request.timeoutInterval = 30
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1",
                             forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw APIError.http(status: status, url: request.url!) }
            guard let html = String(data: data, encoding: .utf8) else { throw APIError.badResponse("Unreadable item trades page.") }
            return try parseItemPageAds(html: html)
        }
    }

    static func parseItemPageAds(html: String) throws -> [TradeAd] {
        guard let json = PageData.jsonVariable("trade_ads", in: html),
              let rows = try? JSONDecoder().decode([[JSONValue]].self, from: json) else {
            throw APIError.badResponse("Couldn't find trade ads on the Rolimons item page.")
        }
        return rows.compactMap(parseAd).sorted { $0.postedAt > $1.postedAt }
    }

    /// Recent feed plus the item pages of the given items, de-duplicated, newest first.
    /// Item pages are fetched one at a time, a moment apart; a failing page is skipped.
    static func adsForItems(_ assetIds: [Int64], maxAge: TimeInterval) async -> (ads: [TradeAd], failures: Int, fetchedAt: Date?) {
        var byId: [Int64: TradeAd] = [:]
        var failures = 0
        var newest: Date?
        if let recent = try? await recentAds(maxAge: maxAge) {
            for ad in recent.entries { byId[ad.id] = ad }
            newest = recent.fetchedAt
        } else {
            failures += 1
        }
        for (index, id) in assetIds.enumerated() {
            let wasCached = Disk.load(Cached<TradeAd>.self, from: "rolimons_itemads_\(id).json")
                .map { Date().timeIntervalSince($0.fetchedAt) < maxAge } ?? false
            if index > 0 && !wasCached { try? await Task.sleep(nanoseconds: 700_000_000) }
            if let page = try? await itemPageAds(id, maxAge: maxAge) {
                for ad in page.entries { byId[ad.id] = ad }
                newest = max(newest ?? page.fetchedAt, page.fetchedAt)
            } else {
                failures += 1
            }
        }
        return (byId.values.sorted { $0.postedAt > $1.postedAt }, failures, newest)
    }
}

/// An ad requesting one or more of my items, with how much it overpays.
struct AdMatch: Identifiable, Equatable {
    let ad: TradeAd
    let requestedOwned: [Int64]
    let offerTotal: Int
    let requestTotal: Int

    var id: Int64 { ad.id }
    var overpay: Int { offerTotal - requestTotal }
    var percent: Double { requestTotal > 0 ? Double(overpay) / Double(requestTotal) * 100 : 0 }

    /// Ads whose REQUEST side includes an item I own, ranked by overpay (value) highest first.
    static func find(in ads: [TradeAd], owned: Set<Int64>, values: [Int64: Int]) -> [AdMatch] {
        var seen = Set<Int64>()
        return ads.compactMap { ad -> AdMatch? in
            guard seen.insert(ad.id).inserted else { return nil }
            let mine = ad.request.items.filter(owned.contains)
            guard !mine.isEmpty else { return nil }
            let request = TradeAd.total(ad.request, values: values)
            guard request > 0 else { return nil }
            return AdMatch(ad: ad, requestedOwned: mine, offerTotal: TradeAd.total(ad.offer, values: values), requestTotal: request)
        }
        .sorted { ($0.overpay, $0.ad.postedAt) > ($1.overpay, $1.ad.postedAt) }
    }
}
