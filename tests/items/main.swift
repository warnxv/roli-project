// Item page logic tests: value history series, labels and Rolimons page history.
import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
    print(condition ? "PASS" : "FAIL", label)
    if !condition { failures += 1 }
}

let t0 = Date(timeIntervalSince1970: 1_700_000_000)
let sources = [
    ItemHistory.Source(date: t0.addingTimeInterval(200), values: ["5": 120, "6": 1]),
    ItemHistory.Source(date: t0, values: ["5": 100]),
    ItemHistory.Source(date: t0.addingTimeInterval(100), values: ["6": 2]),          // other item only
    ItemHistory.Source(date: t0.addingTimeInterval(200), values: ["5": 125]),        // same time, later source wins
]
let now = t0.addingTimeInterval(300)
let series = ItemHistory.series(for: 5, sources: sources, current: 130, now: now)
check(series.map(\.value) == [100, 125, 130], "series sorted oldest first, current appended (\(series.map(\.value)))")
check(series.map(\.date) == [t0, t0.addingTimeInterval(200), now], "one point per timestamp")
check(ItemHistory.series(for: 9, sources: sources, current: nil).isEmpty, "unknown item has no history")
check(ItemHistory.series(for: 9, sources: sources, current: 50, now: now).count == 1, "only current value gives a single point")

// Range windows
let day: TimeInterval = 86_400
let pts = [ItemHistory.Point(date: now.addingTimeInterval(-40 * day), value: 10),
           ItemHistory.Point(date: now.addingTimeInterval(-10 * day), value: 20),
           ItemHistory.Point(date: now.addingTimeInterval(-2 * day), value: 30),
           ItemHistory.Point(date: now.addingTimeInterval(-3600), value: 40)]
check(ItemHistory.window(pts, range: .current, now: now).map(\.value) == [10, 20, 30, 40], "current chart keeps every point")
let month = ItemHistory.window(pts, range: .month, now: now)
check(month.map(\.value) == [10, 20, 30, 40] && month.first?.date == now.addingTimeInterval(-30 * day),
      "month starts with the value in force 30 days ago")
check(ItemHistory.window(pts, range: .week, now: now).map(\.value) == [20, 30, 40], "week window")
check(ItemHistory.window(pts, range: .day, now: now).map(\.value) == [30, 40], "day window")
check(ItemHistory.window([pts[3]], range: .day, now: now).map(\.value) == [40], "no earlier point, nothing added")

// Value at a point in time
check(ItemHistory.value(for: .current, in: pts, now: now) == 40, "current value is the latest")
check(ItemHistory.value(for: .day, in: pts, now: now) == 30, "value a day ago")
check(ItemHistory.value(for: .week, in: pts, now: now) == 20, "value a week ago")
check(ItemHistory.value(for: .month, in: pts, now: now) == 10, "value a month ago")
check(ItemHistory.value(for: .month, in: Array(pts.suffix(2)), now: now) == nil, "no data from a month ago")

check(ItemHistory.demandLabel(0) == "Terrible" && ItemHistory.demandLabel(4) == "Amazing", "demand labels")
check(ItemHistory.demandLabel(-1) == "None" && ItemHistory.demandLabel(9) == "None", "unknown demand")
check(ItemHistory.trendLabel(0) == "Lowering" && ItemHistory.trendLabel(3) == "Raising", "trend labels")
check(ItemHistory.trendLabel(-1) == "None", "unknown trend")

// Short formats
check(ShortFormat.ago(now.addingTimeInterval(-5), now: now) == "now", "ago now")
check(ShortFormat.ago(now.addingTimeInterval(-45), now: now) == "45s", "ago seconds")
check(ShortFormat.ago(now.addingTimeInterval(-180), now: now) == "3m", "ago minutes")
check(ShortFormat.ago(now.addingTimeInterval(-7200), now: now) == "2h", "ago hours")
check(ShortFormat.ago(now.addingTimeInterval(-5 * day), now: now) == "5d", "ago days")
check(ShortFormat.number(950) == "950" && ShortFormat.number(12_500) == "12.5K" && ShortFormat.number(1_000) == "1K",
      "number thousands (\(ShortFormat.number(12_500)), \(ShortFormat.number(1_000)))")
check(ShortFormat.number(1_200_000) == "1.2M" && ShortFormat.number(110_000_000) == "110M" && ShortFormat.number(250_000) == "250K",
      "number millions (\(ShortFormat.number(110_000_000)), \(ShortFormat.number(250_000)))")

// Trade ad totals and badge
let ad = TradeAd(id: 1, postedAt: now, userId: 1, username: "u",
                 offer: .init(items: [1, 2], robux: 100, tags: []), request: .init(items: [3], robux: 0, tags: [5]))
let vals: [Int64: Int] = [1: 1000, 2: 500, 3: 1400]
check(TradeAd.total(ad.offer, values: vals) == 1600 && TradeAd.total(ad.request, values: vals) == 1400, "side totals include robux")
check(ad.requests(3) && !ad.requests(1), "request filter looks only at the request side")
check(abs((TradeAd.percentForTaker(offer: 1600, request: 1400) ?? 0) - 14.2857) < 0.01, "badge percent for the taker")
check(TradeAd.percentForTaker(offer: 1600, request: 0) == nil, "no badge for tag-only requests")

// Merge and downsample
let m = ItemHistory.merge([[ItemHistory.Point(date: t0, value: 1), ItemHistory.Point(date: now, value: 2)],
                           [ItemHistory.Point(date: now, value: 3)]])
check(m.map(\.value) == [1, 3], "merge: later list wins on the same timestamp")
let many = (0..<5000).map { ItemHistory.Point(date: t0.addingTimeInterval(Double($0) * 60), value: $0) }
let small = ItemHistory.downsample(many, maxPoints: 500)
check(small.count <= 500 && small.last == many.last && small.first?.date ?? now <= many[10].date,
      "downsample keeps <= 500 points and the latest (\(small.count))")
check(ItemHistory.downsample(Array(many.prefix(10))).count == 10, "short series unchanged")

// Page variable extraction, including brackets inside strings
let html = #"<script>var other = 1; var value_changes = [[1,0,null,"a]b"],[2,1,null,500]]; var history_data = {"timestamp":[10,20],"rap":[5,null]};</script>"#
let parsed = RolimonsItemHistory.parse(html: html, now: now)
check(parsed?.values == [[2, 500]], "value changes: only type 1, strings with brackets skipped (\(String(describing: parsed?.values)))")
check(parsed?.raps == [[10, 5]], "rap samples, nulls skipped")
check(RolimonsItemHistory.parse(html: "<html></html>") == nil, "page without history returns nil")

// Live Rolimons item pages
do {
    let items = try await RolimonsAPI.cachedOrFetch()
    for (id, expectValue) in [(Int64(527365852), true), (Int64(1028606), false), (Int64(2528066922), false)] {
        let started = Date()
        let h = try await RolimonsItemHistory.load(id)
        let secs = Date().timeIntervalSince(started)
        let live = items.items[String(id)]
        print("history \(id): \(h.values.count) value changes, \(h.raps.count) RAP samples, \(String(format: "%.1f", secs))s")
        check(h.raps.count > 1000, "\(id) has long RAP history")
        check(expectValue ? h.values.count > 10 : true, "\(id) value changes present when it has a value")
        if expectValue, let value = live?.value {
            check(h.values.last?[1] == value, "\(id) latest value change matches Rolimons value \(value) (\(h.values.last?[1] ?? -1))")
        }
        if let rap = live?.rap, let last = h.raps.last?[1] {
            check(abs(last - rap) <= max(rap / 10, 5), "\(id) latest RAP sample \(last) close to current RAP \(rap)")
        }
        let again = try await RolimonsItemHistory.load(id)
        check(abs(again.fetchedAt.timeIntervalSince(h.fetchedAt)) < 1, "\(id) served from the 1-hour cache")
    }
} catch {
    check(false, "live history failed: \(error)")
}

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
