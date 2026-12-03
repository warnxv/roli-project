// Risk logic tests, with synthetic items and live Rolimons data.
import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
    print(condition ? "PASS" : "FAIL", label)
    if !condition { failures += 1 }
}

func item(_ id: Int64, value: Int = 1000, demand: Int = 2, trend: Int = 2,
          projected: Bool = false, rare: Bool = false) -> CatalogItem {
    CatalogItem(id: id, name: "Item \(id)", acronym: "", value: value, rap: value, hasValue: true,
                demand: demand, trend: trend, projected: projected, hyped: false, rare: rare)
}
func kinds(_ w: [RiskWarning]) -> Set<RiskWarning.Kind> { Set(w.map(\.kind)) }

let now = Date()
let day: TimeInterval = 24 * 60 * 60

// Individual warnings
let clean = item(1)
check(RiskAnalyzer.warnings(for: [clean], history: []).isEmpty, "normal item has no warnings")
check(RiskAnalyzer.level(items: [clean], warnings: []) == .safe, "no warnings is Safe")
check(RiskAnalyzer.level(items: [], warnings: []) == nil, "no items has no label")

check(kinds(RiskAnalyzer.warnings(for: [item(2, projected: true)], history: [])) == [.projected], "projected warns")
check(kinds(RiskAnalyzer.warnings(for: [item(3, demand: 0)], history: [])) == [.terribleDemand], "terrible demand warns")
check(kinds(RiskAnalyzer.warnings(for: [item(4, demand: 1)], history: [])) == [.lowDemand], "low demand warns")
check(RiskAnalyzer.warnings(for: [item(5, demand: -1)], history: []).isEmpty, "unknown demand does not warn")
check(kinds(RiskAnalyzer.warnings(for: [item(6, trend: 0)], history: [])) == [.fallingTrend], "falling trend warns")
check(RiskAnalyzer.warnings(for: [item(7, trend: 3)], history: []).isEmpty, "rising trend does not warn")
check(kinds(RiskAnalyzer.warnings(for: [item(8, rare: true)], history: [])) == [.rare], "rare warns")

// Value drop from snapshots
let dropHistory = [RiskAnalyzer.ValueHistoryPoint(date: now - 10 * day, values: ["9": 1500]),
                   RiskAnalyzer.ValueHistoryPoint(date: now - 2 * day, values: ["9": 1200])]
let dropped = RiskAnalyzer.warnings(for: [item(9, value: 1000)], history: dropHistory, now: now)
check(kinds(dropped) == [.valueDropped], "value drop vs recent snapshot warns")
check(dropped.first?.message.contains("1,500") == true, "drop message uses the recent peak (\(dropped.first?.message ?? "-"))")
let oldHistory = [RiskAnalyzer.ValueHistoryPoint(date: now - 60 * day, values: ["9": 5000])]
check(RiskAnalyzer.warnings(for: [item(9, value: 1000)], history: oldHistory, now: now).isEmpty, "drops older than 30 days ignored")
let riseHistory = [RiskAnalyzer.ValueHistoryPoint(date: now - 2 * day, values: ["9": 800])]
check(RiskAnalyzer.warnings(for: [item(9, value: 1000)], history: riseHistory, now: now).isEmpty, "value rise does not warn")

// Overall level
let caution = RiskAnalyzer.warnings(for: [item(10, demand: 1)], history: [])
check(RiskAnalyzer.level(items: [item(10, demand: 1)], warnings: caution) == .caution, "one mild warning is Caution")
let severe = RiskAnalyzer.warnings(for: [item(11, projected: true)], history: [])
check(RiskAnalyzer.level(items: [item(11, projected: true)], warnings: severe) == .avoid, "projected is Avoid")
let three = [item(12, demand: 1), item(13, trend: 0), item(14, rare: true)]
check(RiskAnalyzer.level(items: three, warnings: RiskAnalyzer.warnings(for: three, history: [])) == .avoid, "3 mild warnings is Avoid")
let dup = item(15, demand: 1)
check(RiskAnalyzer.warnings(for: [dup, dup], history: []).count == 1, "duplicate items warn once")

// Owned items use Rolimons details when listed, inventory numbers otherwise
let known = item(20, value: 5000, demand: 0)
let fromRolimons = CatalogItem.owned(assetId: 20, name: "x", value: 1, rap: 1, lookup: [20: known])
check(fromRolimons == known, "owned item uses Rolimons details")
let unlisted = CatalogItem.owned(assetId: 21, name: "Unlisted", value: 300, rap: 300, lookup: [20: known])
check(unlisted.name == "Unlisted" && unlisted.value == 300 && unlisted.demand == -1, "owned item not on Rolimons keeps its own numbers")
check(RiskAnalyzer.warnings(for: [unlisted], history: []).isEmpty, "unlisted owned item has no Rolimons warnings")

// Warnings cover both sides
let both = [item(22, projected: true), item(23, demand: 1)]
check(kinds(RiskAnalyzer.warnings(for: both, history: [])) == [.projected, .lowDemand], "warnings for give and get items")

// Live Rolimons data produces the expected warnings
do {
    let items = CatalogItem.all(from: try await RolimonsAPI.cachedOrFetch())
    for (label, pick, kind) in [
        ("projected", { (i: CatalogItem) in i.projected }, RiskWarning.Kind.projected),
        ("terrible demand", { $0.demand == 0 }, .terribleDemand),
        ("falling trend", { $0.trend == 0 }, .fallingTrend),
        ("rare", { $0.rare }, .rare),
    ] as [(String, (CatalogItem) -> Bool, RiskWarning.Kind)] {
        if let live = items.first(where: pick) {
            let w = RiskAnalyzer.warnings(for: [live], history: [])
            check(kinds(w).contains(kind), "live \(label) item warns: \(live.name)")
        } else {
            print("SKIP no live \(label) item")
        }
    }
    let counts = (items.filter(\.projected).count, items.filter { $0.demand == 0 }.count,
                  items.filter { $0.trend == 0 }.count, items.filter(\.rare).count)
    print("live counts projected/terrible/falling/rare:", counts)
} catch {
    check(false, "Rolimons fetch failed: \(error)")
}

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
