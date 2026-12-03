// Trade Ads and market activity tests against live Rolimons data.
import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
    print(condition ? "PASS" : "FAIL", label)
    if !condition { failures += 1 }
}

// Parsing a known ad layout
let sample: [JSONValue] = [.number(1), .number(1_700_000_000), .number(42), .string("someone"),
                           .object(["items": .array([.number(10), .number(20)]), "robux": .number(500)]),
                           .object(["items": .array([.number(30)]), "tags": .array([.number(4), .number(10)])])]
if let ad = RolimonsMarket.parseAd(sample) {
    check(ad.offer.items == [10, 20] && ad.offer.robux == 500, "offer items and robux parsed")
    check(ad.request.items == [30] && ad.request.tags == [4, 10], "request items and tags parsed")
    check(ad.involves([20]) && ad.involves([30]) && !ad.involves([99]), "involves my items (offer or request)")
} else {
    check(false, "sample ad parses")
}
check(RolimonsMarket.parseAd([.number(1)]) == nil, "malformed ad rejected")
check(RolimonsMarket.parseActivity([.number(1_700_000_000), .number(1), .number(5), .number(123)])?.amount == 123,
      "activity parsed")

// Live data
do {
    let items = try await RolimonsAPI.cachedOrFetch()
    let ads = try await RolimonsMarket.recentAds(maxAge: 0)
    check(ads.entries.count > 50, "live ads parsed (\(ads.entries.count))")
    check(zip(ads.entries, ads.entries.dropFirst()).allSatisfy { $0.postedAt >= $1.postedAt }, "ads newest first")
    check(ads.entries.allSatisfy { !$0.offer.items.isEmpty }, "every ad offers items")
    let allIds = ads.entries.flatMap { $0.offer.items + $0.request.items }
    let known = allIds.filter { items.items[String($0)] != nil }.count
    print("ad item IDs known to Rolimons:", known, "/", allIds.count)
    let tags = Set(ads.entries.flatMap { $0.request.tags })
    check(tags.allSatisfy { TradeAd.tagNames[$0] != nil }, "all live tags have names \(tags.sorted())")
    let anyOwned = Set(ads.entries.first!.offer.items)
    check(ads.entries.filter { $0.involves(anyOwned) }.count >= 1, "owned-items filter matches")

    let cachedAgain = try await RolimonsMarket.recentAds(maxAge: 300)
    check(abs(cachedAgain.fetchedAt.timeIntervalSince(ads.fetchedAt)) < 1 && cachedAgain.entries == ads.entries,
          "ads served from cache within max age")

    let activity = try await RolimonsMarket.recentActivity(maxAge: 0)
    check(!activity.entries.isEmpty, "live activity parsed (\(activity.entries.count))")
    check(Set(activity.entries.map(\.kind)).isSubset(of: [0, 1]), "activity types are 0/1")
    for kind in [0, 1] {
        let entries = activity.entries.filter { $0.kind == kind }
        let rapMatches = entries.filter { items.items[String($0.assetId)]?.rap == $0.amount }.count
        print("activity type \(kind): \(entries.count) entries, amount equals current Rolimons RAP for \(rapMatches)")
    }
} catch {
    check(false, "live fetch failed: \(error)")
}

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
