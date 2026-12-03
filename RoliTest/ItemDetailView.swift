import SwiftUI

struct ItemDetailView: View {
    let route: ItemRoute
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @State private var history: [ItemHistory.Point] = []
    @State private var rapHistory: [ItemHistory.Point] = []
    @State private var range: ItemHistory.Range = .current

    private var item: CatalogItem? { catalog.byId[route.id] }
    /// Fallback numbers for an owned item Rolimons doesn't list.
    private var ownedRow: InventoryRow? { inventory.state?.rows.first { $0.assetId == route.id } }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                Picker("When", selection: $range) {
                    ForEach(ItemHistory.Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                numbers
                details
                chartCard
            }
            .padding(16)
        }
        .background(Theme.background.ignoresSafeArea())
        .darkNavigationBar(item?.name ?? route.name)
        .task { await load() }
    }

    // MARK: Cards

    private var header: some View {
        HStack(spacing: 14) {
            ItemThumb(id: route.id, size: 84, fallbackURL: ownedRow?.thumbnailURL)
            VStack(alignment: .leading, spacing: 4) {
                Text(item?.name ?? route.name)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Theme.text)
                if let acronym = item?.acronym, !acronym.isEmpty {
                    Text(acronym).font(.subheadline).foregroundColor(Theme.muted)
                }
                if let count = ownedRow?.count {
                    Text("You own \(count)").font(.caption).foregroundColor(Theme.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    /// Value and RAP now, or as they were at the start of the selected range, with the change since.
    private var numbers: some View {
        let currentValue = item?.value ?? ownedRow?.value
        let currentRAP = item?.rap ?? ownedRow?.rap
        let isCurrent = range == .current
        let value = isCurrent ? currentValue : ItemHistory.value(for: range, in: history)
        let rap = isCurrent ? currentRAP : ItemHistory.value(for: range, in: rapHistory)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isCurrent ? "Value" : "Value \(range.rawValue.lowercased())")
                        .font(.caption).foregroundColor(Theme.muted)
                    HStack(spacing: 6) {
                        Text(value.map { $0.formatted() } ?? "–")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .valueFade(value)
                        if isCurrent, let ownedRow { TrendArrow(trend: ownedRow.valueTrend) }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("RAP").font(.caption).foregroundColor(Theme.muted)
                    Text(rap.map { $0.formatted() } ?? "–")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Theme.muted)
                        .valueFade(rap)
                }
            }

            if !isCurrent {
                if let then = value, let now = currentValue {
                    HStack(spacing: 4) {
                        Text("Now \(now.formatted())").font(.caption).foregroundColor(Theme.muted)
                        TrendArrow(trend: Trend.between(old: then, new: now), size: 10)
                        if then > 0 {
                            Text(String(format: "%+.1f%%", Double(now - then) / Double(then) * 100))
                                .font(.caption).foregroundColor(Theme.muted)
                        }
                    }
                } else {
                    Text("No snapshot from \(range.rawValue.lowercased()) yet.")
                        .font(.caption).foregroundColor(Theme.faint)
                }
            } else if item?.hasValue == false {
                Text("No Rolimons value, shown as RAP").font(.caption2).foregroundColor(Theme.faint)
            }
        }
        .card()
    }

    private var details: some View {
        VStack(spacing: 10) {
            detailLine("Demand", item.map { ItemHistory.demandLabel($0.demand) } ?? "Unknown")
            Divider().overlay(Theme.divider)
            detailLine("Trend", item.map { ItemHistory.trendLabel($0.trend) } ?? "Unknown")
            if let item, item.projected || item.rare || item.hyped {
                Divider().overlay(Theme.divider)
                HStack(spacing: 8) {
                    if item.projected { flag("Projected") }
                    if item.rare { flag("Rare") }
                    if item.hyped { flag("Hyped") }
                    Spacer()
                }
            }
        }
        .card()
    }

    private var chartCard: some View {
        NavigationLink {
            ValueHistoryView(id: route.id, name: item?.name ?? route.name, hasValue: item?.hasValue ?? false,
                             currentValue: item?.value ?? ownedRow?.value, currentRAP: item?.rap ?? ownedRow?.rap,
                             initial: ItemHistories(values: history, raps: rapHistory))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 18))
                    .foregroundColor(Theme.text)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Value History")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Theme.text)
                    Text(history.count >= 2 ? "\(history.count) recorded values" : "Not enough history yet")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Theme.faint)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    // MARK: Helpers

    private func detailLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundColor(Theme.muted)
            Spacer()
            Text(value).font(.subheadline).foregroundColor(Theme.text)
        }
    }

    private func flag(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundColor(Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Theme.cardRaised)
            .clipShape(Capsule())
    }

    private func load() async {
        await catalog.reload()
        // Uses Rolimons history only if it's already cached; it is fetched when Value History is opened.
        let built = ItemHistoryBuilder.build(
            id: route.id, rolimons: RolimonsItemHistory.cached(route.id), hasValue: item?.hasValue ?? false,
            currentValue: item?.value ?? ownedRow?.value, currentRAP: item?.rap ?? ownedRow?.rap)
        history = built.values
        rapHistory = built.raps
    }
}
