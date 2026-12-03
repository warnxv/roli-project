// What Changed and Market Pulse snapshot logic tests.
import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
    print(condition ? "PASS" : "FAIL", label)
    if !condition { failures += 1 }
}

// --- What Changed
let old: [String: Holding] = [
    "1": Holding(name: "Same", count: 1, value: 100, rap: 100),
    "2": Holding(name: "Up", count: 1, value: 100, rap: 100),
    "3": Holding(name: "RapSmall", count: 1, value: 50, rap: 1000),
    "4": Holding(name: "RapBig", count: 1, value: 50, rap: 1000),
    "5": Holding(name: "Gone", count: 2, value: 10, rap: 10),
    "6": Holding(name: "Copies", count: 3, value: 10, rap: 10),
]
let new: [String: Holding] = [
    "1": Holding(name: "Same", count: 1, value: 100, rap: 100),
    "2": Holding(name: "Up", count: 1, value: 150, rap: 100),
    "3": Holding(name: "RapSmall", count: 1, value: 50, rap: 1090),
    "4": Holding(name: "RapBig", count: 1, value: 50, rap: 1100),
    "6": Holding(name: "Copies", count: 1, value: 10, rap: 10),
    "7": Holding(name: "New", count: 1, value: 10, rap: 10),
]
let r = WhatChanged.compare(old: old, new: new)
check(r.valueChanges.map(\.name) == ["Up"], "value change detected (\(r.valueChanges.map(\.name)))")
check(r.valueChanges.first?.old == 100 && r.valueChanges.first?.new == 150, "value change keeps old and new")
check(r.rapChanges.map(\.name) == ["RapBig"], "RAP shown only at 10% or more (\(r.rapChanges.map(\.name)))")
check(r.gained.map(\.name) == ["New"] && r.gained.first?.copies == 1, "gained item")
check(Set(r.lost.map(\.name)) == ["Gone", "Copies"], "lost items, including fewer copies")
check(r.lost.first { $0.name == "Gone" }?.copies == 2 && r.lost.first { $0.name == "Copies" }?.copies == 2, "lost copy counts")
check(WhatChanged.compare(old: old, new: old).isEmpty, "nothing changed")
let down = WhatChanged.compare(old: ["1": Holding(name: "D", count: 1, value: 100, rap: 1000)],
                               new: ["1": Holding(name: "D", count: 1, value: 80, rap: 850)])
check(down.valueChanges.count == 1 && down.rapChanges.count == 1, "drops are reported too")

// --- Market snapshots
func snap(_ values: [String: Int], projected: [String] = [], at: Date = Date()) -> MarketSnapshot {
    MarketSnapshot(takenAt: at, values: values, names: Dictionary(uniqueKeysWithValues: values.keys.map { ($0, "N\($0)") }),
                   projected: projected)
}
let a = snap(["1": 100, "2": 1000, "3": 50, "4": 10], projected: ["4"])
let b = snap(["1": 120, "2": 700, "3": 50, "4": 10, "5": 99], projected: ["3", "4"])
let moves = MarketSnapshots.biggestMoves(from: a, to: b)
check(moves.map(\.id) == ["2", "1"], "biggest moves first, unchanged and new items ignored (\(moves.map(\.id)))")
check(abs((moves.first?.percent ?? 0) + 30) < 0.001, "move percent")
check(MarketSnapshots.newlyProjected(from: a, to: b) == ["3"], "newly projected")
check(MarketSnapshots.biggestMoves(from: a, to: a).isEmpty, "no moves between identical snapshots")

// Live: building a snapshot from Rolimons data
do {
    let cache = try await RolimonsAPI.cachedOrFetch()
    let s = MarketSnapshots.snapshot(of: cache)
    check(s.names.count == cache.items.count, "snapshot names every item (\(s.names.count))")
    check(s.values.count == cache.items.values.filter { $0.value != nil }.count, "snapshot values only valued items (\(s.values.count))")
    check(s.projected.count == cache.items.values.filter(\.projected).count, "snapshot projected flags (\(s.projected.count))")
} catch {
    check(false, "Rolimons fetch failed: \(error)")
}

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
