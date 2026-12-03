import SwiftUI

struct ItemSearchView: View {
    @EnvironmentObject private var catalog: ItemCatalog
    @State private var query = ""
    @State private var sort: ItemSearchSort = .value
    @State private var changes: [Int64: Double] = [:]
    @State private var market: [(date: Date, values: [String: Int])] = []

    var body: some View {
        let results = CatalogItem.searchSorted(catalog.items, query: query, sort: sort, changes: changes)
        List {
            Section {
                darkRow {
                    Picker("Sort", selection: $sort) {
                        ForEach(ItemSearchSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if sort == .change && changes.isEmpty {
                    darkRow { note("Recent change needs at least two saved market updates. Open the app again later.") }
                }
            }
            if catalog.items.isEmpty && catalog.isLoading {
                Section { PlaceholderRows() }
            } else if let error = catalog.errorMessage, catalog.items.isEmpty {
                Section { darkRow { note(error) } }
            }
            Section {
                if results.isEmpty && !catalog.items.isEmpty {
                    emptyRow("magnifyingglass", sort == .change && query.isEmpty ? "No recent value changes yet." : "No items match.")
                }
                ForEach(results) { item in
                    darkRow {
                        ItemLink(id: item.id, name: item.name) {
                            SearchResultLine(item: item, change: changes[item.id], spark: spark(item))
                        }
                    }
                }
            } footer: {
                if !catalog.items.isEmpty {
                    Text("\(results.count) shown").font(.caption2).foregroundColor(Theme.faint)
                }
            }
        }
        .cardList()
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Item name or acronym")
        .darkNavigationBar("Item Search")
        .task {
            await catalog.reload(maxAge: Config.cacheMaxAge)
            let snaps = MarketSnapshots.all()
            changes = MarketSnapshots.recentChanges(snaps)
            market = snaps.map { (date: $0.takenAt, values: $0.values) }
        }
    }
}

extension ItemSearchView {
    /// 30-day value line from saved market snapshots (only items whose value changed have a shape).
    fileprivate func spark(_ item: CatalogItem) -> [Int] {
        guard !market.isEmpty else { return [] }
        let key = String(item.id)
        let history = market.compactMap { s in s.values[key].map { HomeStats.Point(date: s.date, value: $0) } }
        return HomeStats.series(history: history, current: item.hasValue ? item.value : nil, days: 30, maxPoints: 24)
    }
}

private struct SearchResultLine: View {
    let item: CatalogItem
    let change: Double?
    let spark: [Int]

    var body: some View {
        HStack(spacing: 12) {
            ItemThumb(id: item.id, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                Text("Demand \(ItemHistory.demandLabel(item.demand))")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
            Spacer(minLength: 8)
            Sparkline(values: spark)
                .frame(width: 44, height: 18)
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 4) {
                    if let change, change.rounded() != 0 {
                        Image(systemName: change > 0 ? "arrow.up" : "arrow.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(change > 0 ? Theme.up : Theme.down)
                    }
                    Text(item.value.formatted())
                        .font(.system(size: 15, weight: .medium).monospacedDigit())
                        .foregroundColor(Theme.text)
                }
                Text(change.map { String(format: "RAP %@ · %+.0f%%", item.rap.formatted(), $0) } ?? "RAP \(item.rap.formatted())")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
        }
        .contentShape(Rectangle())
    }
}
