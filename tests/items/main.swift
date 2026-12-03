// Item page logic tests: value history series and labels.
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

check(ItemHistory.demandLabel(0) == "Terrible" && ItemHistory.demandLabel(4) == "Amazing", "demand labels")
check(ItemHistory.demandLabel(-1) == "None" && ItemHistory.demandLabel(9) == "None", "unknown demand")
check(ItemHistory.trendLabel(0) == "Lowering" && ItemHistory.trendLabel(3) == "Raising", "trend labels")
check(ItemHistory.trendLabel(-1) == "None", "unknown trend")

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
