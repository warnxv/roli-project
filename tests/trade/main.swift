// Trade Calculator logic tests. Run on the macOS CI runner against live Rolimons data.
import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
    print(condition ? "PASS" : "FAIL", label)
    if !condition { failures += 1 }
}

// Verdict: fair within 5% of what you give.
check(TradeVerdict.evaluate(give: 0, get: 0) == nil, "empty trade has no verdict")
check(TradeVerdict.evaluate(give: 0, get: 100) == .win, "getting something for nothing is a win")
check(TradeVerdict.evaluate(give: 100, get: 0) == .lose, "giving something for nothing is a loss")
check(TradeVerdict.evaluate(give: 100, get: 100) == .fair, "equal is fair")
check(TradeVerdict.evaluate(give: 100, get: 105) == .fair, "+5% is fair")
check(TradeVerdict.evaluate(give: 100, get: 95) == .fair, "-5% is fair")
check(TradeVerdict.evaluate(give: 100, get: 106) == .win, "+6% is a win")
check(TradeVerdict.evaluate(give: 100, get: 94) == .lose, "-6% is a loss")
check(TradeVerdict.percent(give: 200, get: 250) == 25, "percent is relative to what you give")
check(TradeVerdict.percent(give: 0, get: 50) == nil, "no percent when giving nothing")

// Live Rolimons list and search.
do {
    let cache = try await RolimonsAPI.cachedOrFetch()
    let items = CatalogItem.all(from: cache)
    check(items.count > 1000, "Rolimons list loaded (\(items.count) items)")
    check(zip(items, items.dropFirst()).allSatisfy { $0.value >= $1.value }, "list sorted by value, highest first")
    check(items.allSatisfy { $0.value == ($0.hasValue ? $0.value : $0.rap) }, "items without a value use RAP")
    check(CatalogItem.search(items, query: "").count == 50, "empty search shows top 50")

    let dominus = CatalogItem.search(items, query: "  DOMINUS ")
    check(!dominus.isEmpty && dominus.allSatisfy { $0.name.lowercased().contains("dominus") },
          "name search is case-insensitive and trimmed (\(dominus.count) results)")
    if let sample = items.first(where: { !$0.acronym.isEmpty }) {
        let byAcronym = CatalogItem.search(items, query: sample.acronym.lowercased())
        check(byAcronym.contains { $0.id == sample.id }, "acronym search finds \(sample.acronym)")
    }
    check(CatalogItem.search(items, query: "zzzz_no_item").isEmpty, "unknown search is empty")

    // Totals for a sample trade.
    let a = items[0], b = items[1]
    let give = [PickedItem(item: a)]
    let get = [PickedItem(item: b), PickedItem(item: b)]
    check(give.totalValue == a.value && get.totalValue == b.value * 2, "side value totals (duplicates count)")
    check(get.totalRAP == b.rap * 2, "side RAP totals")
    print("sample:", a.name, a.value, "vs 2x", b.name, b.value, "->",
          TradeVerdict.evaluate(give: give.totalValue, get: get.totalValue)?.rawValue ?? "none")
} catch {
    check(false, "Rolimons fetch failed: \(error)")
}

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
