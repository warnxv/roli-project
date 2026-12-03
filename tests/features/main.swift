// New-feature logic tests: counter-offers, Trade Finder, ad matches, alerts, item search, other players.
import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
    print(condition ? "PASS" : "FAIL", label)
    if !condition { failures += 1 }
}

func item(_ id: Int64, _ value: Int, rap: Int? = nil, demand: Int = 2, trend: Int = 2, projected: Bool = false) -> CatalogItem {
    CatalogItem(id: id, name: "Item \(id)", acronym: "", value: value, rap: rap ?? value, hasValue: true,
                demand: demand, trend: trend, projected: projected, hyped: false, rare: false)
}

func throwsError(_ body: () throws -> Void) -> Bool {
    do { try body(); return false } catch { return true }
}

// MARK: Counter-offer
do {
    let a = item(1, 10_000), b = item(2, 3_000), c = item(3, 1_000), big = item(4, 50_000)
    // Losing: give 10,000, get 7,000 (-30%). My spare items: b (3,000), c (1,000). Removing isn't possible (1 item).
    let lose = CounterOffer.suggestions(give: [a], get: [item(9, 7_000)], myItems: [a, b, c], theirItems: nil)
    check(lose.isEmpty || lose.allSatisfy { if case .addGive = $0.action { return false }; return true },
          "losing trade never suggests giving more")
    // Losing with their inventory: they own 3,000 and 50,000 items; asking for the 3,000 makes it fair.
    let ask = CounterOffer.suggestions(give: [a], get: [item(9, 7_000)], myItems: [a], theirItems: [b, big])
    check(ask.first?.action == .addGet(b), "asks for their item that closes the gap")
    check(abs((ask.first?.resultPercent ?? 99)) <= 5, "suggested result is fair (\(ask.first?.resultPercent ?? 99))")
    check(!ask.contains { $0.item.id == 4 }, "never suggests something that makes it worse")
    // Winning big: give 10,000 + 3,000, get 20,000. Fix by adding my 3,000 item? or removing? Get side fixed.
    let win = CounterOffer.suggestions(give: [a], get: [item(9, 13_000)], myItems: [a, b, c], theirItems: nil)
    check(win.first?.action == .addGive(b), "overpaid: suggests adding my item to be fair (\(win.map(\.title)))")
    check(!win.contains { $0.item.id == 1 }, "doesn't add a copy already on my side")
    let remove = CounterOffer.suggestions(give: [a, b], get: [item(9, 9_800)], myItems: [a, b], theirItems: nil)
    check(remove.first?.action == .removeGive(b), "suggests removing an item I give")
    check(CounterOffer.suggestions(give: [a], get: [item(9, 10_200)], myItems: [b], theirItems: nil).isEmpty,
          "fair trade has no suggestions")
    let many = CounterOffer.suggestions(give: [a], get: [item(9, 5_000)], myItems: [],
                                        theirItems: (10..<30).map { item(Int64($0), 4_000 + $0 * 50) })
    check(many.count == 3, "at most 3 suggestions")
    let full = CounterOffer.suggestions(give: [a], get: [item(5, 1), item(6, 1), item(7, 1), item(8, 1)],
                                        myItems: [], theirItems: [item(20, 9_000)])
    check(full.isEmpty, "respects 4 items per side")
}

// MARK: Trade Finder
do {
    let give = [item(1, 10_000)]
    check(TradeFinder.status(give: 10_000, get: 6_800, target: .fair) == .needMore(2_700), "need more: \(TradeFinder.status(give: 10_000, get: 6_800, target: .fair))")
    if case let .onTarget(p) = TradeFinder.status(give: 10_000, get: 10_300, target: .fair) {
        check(abs(p - 3) < 0.01, "on target +3%")
    } else { check(false, "on target status") }
    if case let .overpaying(p) = TradeFinder.status(give: 10_000, get: 11_300, target: .fair) {
        check(abs(p - 8) < 0.01, "overpaying 8% beyond fair")
    } else { check(false, "overpaying status") }
    check(TradeFinder.status(give: 0, get: 0, target: .fair) == .empty, "empty")
    check(TradeFinder.gap(give: 10_000, get: 0, target: .bigWin) == 12_250, "big win aims for +22.5%")

    let pool = [item(10, 10_000, demand: 4, trend: 3), item(11, 9_500, demand: 1, trend: 0),
                item(12, 9_800, projected: true), item(13, 30_000), item(14, 5_000, demand: 3),
                item(15, 9_900, rap: 13_000, demand: 2), item(1, 10_000)]
    let recs = TradeFinder.recommendations(give: give, get: [], pool: pool, mode: .any, target: .fair, recentChange: [11: 0, 15: 4])
    let ids = recs.map(\.item.id)
    check(ids.first == 10, "best: fits gap, amazing demand, rising (\(ids))")
    check(!ids.contains(12), "skips projected")
    check(!ids.contains(13), "skips items that overshoot")
    check(!ids.contains(1), "skips items already on a side")
    check(recs.first?.tags.contains("Fills gap") == true && recs.first?.tags.contains("Good demand") == true, "tags on best")
    check(recs.first { $0.item.id == 15 }?.tags.contains("Undervalued") == true, "RAP well above value is undervalued")
    check(recs.first { $0.item.id == 15 }?.tags.contains("Rising") == true, "recent value increase is rising")
    let up = TradeFinder.recommendations(give: [item(1, 4_000), item(2, 6_000)], get: [], pool: pool, mode: .upgrade, target: .fair, recentChange: [:])
    check(up.allSatisfy { $0.item.value > 6_000 }, "upgrade only suggests items above my best")
    let down = TradeFinder.recommendations(give: give, get: [], pool: pool, mode: .downgrade, target: .fair, recentChange: [:])
    check(down.allSatisfy { $0.item.value < 10_000 }, "downgrade only suggests smaller items")
    let partial = TradeFinder.recommendations(give: give, get: [item(20, 4_000)], pool: pool, mode: .any, target: .fair, recentChange: [:])
    check(partial.first?.item.id == 14, "recommendations follow the remaining gap (\(partial.map(\.item.id)))")
    let full = TradeFinder.recommendations(give: give, get: (20..<24).map { item(Int64($0), 1) }, pool: pool, mode: .any, target: .fair, recentChange: [:])
    check(full.isEmpty, "no recommendations when get side is full")

    let ads = [TradeAd(id: 1, postedAt: Date(), userId: 1, username: "a", offer: .init(items: [10], robux: 0, tags: []), request: .init(items: [1], robux: 0, tags: [])),
               TradeAd(id: 2, postedAt: Date(), userId: 1, username: "b", offer: .init(items: [11], robux: 0, tags: []), request: .init(items: [1], robux: 0, tags: []))]
    check(TradeFinder.matchingAds(ads, give: [1], get: [10]).map(\.id) == [1], "find ads offering my pick and requesting what I give")
}

// MARK: Ad matches + alerts
do {
    let now = Date()
    func ad(_ id: Int64, offer: [Int64], request: [Int64]) -> TradeAd {
        TradeAd(id: id, postedAt: now.addingTimeInterval(Double(id)), userId: id, username: "u\(id)",
                offer: .init(items: offer, robux: 0, tags: []), request: .init(items: request, robux: 0, tags: []))
    }
    let values: [Int64: Int] = [1: 1_000, 2: 1_500, 3: 800, 7: 500]
    let ads = [ad(1, offer: [2], request: [1]), ad(2, offer: [3], request: [1]), ad(3, offer: [2], request: [7]),
               ad(4, offer: [2, 3], request: [1, 7]), ad(1, offer: [2], request: [1])]
    let matches = AdMatch.find(in: ads, owned: [1], values: values)
    check(matches.map(\.id) == [4, 1, 2], "matches only ads requesting my item, ranked by overpay (\(matches.map(\.id)))")
    check(matches.first?.overpay == 800 && abs((matches.first?.percent ?? 0) - 53.33) < 0.1, "overpay value and %")
    check(matches.first?.requestedOwned == [1], "records which of my items are wanted")

    var state = AdAlertState(enabled: true)
    check(state.takeNew(matches).isEmpty, "first check seeds silently")
    check(state.takeNew(matches).isEmpty, "no repeat alerts")
    let newer = AdMatch.find(in: ads + [ad(9, offer: [2], request: [1])], owned: [1], values: values)
    check(state.takeNew(newer).map(\.id) == [9], "only the new ad alerts")
    state.alerted = Array(1...3100).map(Int64.init)
    _ = state.takeNew([])
    check(state.alerted.count <= AdAlertState.maxRemembered, "memory is capped")
    let text = AdAlertText.body(matches[1], names: [1: "Thing"])
    check(text.contains("u1") && text.contains("Thing") && text.contains("+50%"), "notification text: \(text)")
}

// MARK: Item search sort
do {
    let items = [item(1, 500, demand: 1), item(2, 900, demand: 4), item(3, 700, demand: 4)]
    check(CatalogItem.searchSorted(items, query: "", sort: .value, changes: [:]).map(\.id) == [2, 3, 1], "sort by value")
    check(CatalogItem.searchSorted(items, query: "", sort: .demand, changes: [:]).map(\.id) == [2, 3, 1], "sort by demand then value")
    check(CatalogItem.searchSorted(items, query: "", sort: .change, changes: [1: -20, 3: 5]).map(\.id) == [1, 3], "sort by recent change size")
    check(CatalogItem.searchSorted(items, query: "item 3", sort: .value, changes: [:]).map(\.id) == [3], "name search")

    let t = Date()
    let snaps = [MarketSnapshot(takenAt: t.addingTimeInterval(-10 * 86_400), values: ["1": 50], names: [:], projected: []),
                 MarketSnapshot(takenAt: t.addingTimeInterval(-86_400), values: ["1": 100, "2": 200], names: [:], projected: []),
                 MarketSnapshot(takenAt: t, values: ["1": 110, "2": 200], names: [:], projected: [])]
    let changes = MarketSnapshots.recentChanges(snaps, now: t)
    check(changes.count == 1 && abs((changes[1] ?? 0) - 10) < 0.01, "recent changes use the last week only (\(changes))")
}

// MARK: Home stats
do {
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let h: Double = 3600
    let pts = [HomeStats.Point(date: now.addingTimeInterval(-50 * h), value: 900),
               HomeStats.Point(date: now.addingTimeInterval(-30 * h), value: 1_000),
               HomeStats.Point(date: now.addingTimeInterval(-2 * h), value: 1_100)]
    let c = HomeStats.change(history: pts, current: 1_200, now: now)
    check(c?.delta == 200 && c?.since == now.addingTimeInterval(-30 * h), "change since the last snapshot a day or more old")
    let young = HomeStats.change(history: [pts[2]], current: 1_200, now: now)
    check(young?.delta == 100, "falls back to the oldest snapshot")
    check(HomeStats.change(history: [], current: 5, now: now) == nil, "no history, no change")
    let week = HomeStats.series(history: pts + [HomeStats.Point(date: now.addingTimeInterval(-200 * h), value: 500)],
                                current: 1_200, now: now)
    check(week == [500, 900, 1_000, 1_100, 1_200], "7-day series starts with value in force (\(week))")
    let long = HomeStats.series(history: (0..<500).map { HomeStats.Point(date: now.addingTimeInterval(Double(-$0) * 60), value: $0) },
                                current: 7, now: now, maxPoints: 48)
    check(long.count == 48 && long.last == 7, "series downsampled to 48 and ends at current")
    let items = HomeStats.itemSeries([(date: now.addingTimeInterval(-h), values: ["5": 10]), (date: now, values: ["5": 12, "6": 3])],
                                     ids: [5, 6, 7], current: [5: 13], now: now)
    check(items[5] == [10, 12, 13] && items[6] == [3] && items[7] == [], "per-item sparklines")
    check(HomeStats.total(["1": Holding(name: "a", count: 2, value: 100, rap: 90)]) == 200, "holdings total counts copies")
    check(ShortFormat.agoPhrase(now, now: now) == "just now" && ShortFormat.agoPhrase(now.addingTimeInterval(-2 * h), now: now) == "2h ago", "ago phrases")
}

// MARK: Live: item trades page, other player inventory
do {
    let page = try await RolimonsMarket.itemPageAds(527365852, maxAge: 0)
    print("itemtrades 527365852: \(page.entries.count) ads")
    check(page.entries.count > 10, "item trades page parsed")
    check(page.entries.allSatisfy { $0.offer.items.contains(527365852) || $0.request.items.contains(527365852) },
          "every page ad involves the item")
    check(throwsError { try RolimonsMarket.parseItemPageAds(html: "<html>var trade_ads_note = \"x\";</html>") },
          "page without ads throws (skipped quietly by callers)")
} catch {
    check(false, "item trades page failed: \(error)")
}

struct NameOnly: Decodable { let name: String }
do {
    let me = try await HTTP.get(URL(string: "https://users.roblox.com/v1/users/3189935095")!, as: NameOnly.self)
    let result = await PlayerInventoryLoader.load(username: me.name, force: true)
    switch result {
    case let .loaded(inv):
        print("player \(inv.username): \(inv.counts.count) distinct limiteds, \(inv.counts.values.reduce(0, +)) total")
        check(inv.userId == 3189935095, "username resolves to my user ID")
        check(!inv.counts.isEmpty, "my inventory loads")
        let again = await PlayerInventoryLoader.load(username: me.name.uppercased())
        if case let .loaded(cached) = again {
            check(abs(cached.fetchedAt.timeIntervalSince(inv.fetchedAt)) < 1, "second load served from 10-min cache")
        } else { check(false, "cached load") }
    default:
        check(false, "my inventory: \(result.message ?? "?")")
    }
    let missing = await PlayerInventoryLoader.load(username: "zz_no_such_user_\(Int.random(in: 100000...999999))x")
    check(missing == .notFound || missing == .rateLimited, "unknown username: \(missing.message ?? "")")
    check(await PlayerInventoryLoader.load(username: "   ") == .notFound, "blank username")
} catch {
    check(false, "user lookup failed: \(error)")
}

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
