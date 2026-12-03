import SwiftUI

struct ItemDetailView: View {
    let route: ItemRoute
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @State private var history: [ItemHistory.Point] = []

    private var item: CatalogItem? { catalog.byId[route.id] }
    /// Fallback numbers for an owned item Rolimons doesn't list.
    private var ownedRow: InventoryRow? { inventory.state?.rows.first { $0.assetId == route.id } }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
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

    private var numbers: some View {
        let value = item?.value ?? ownedRow?.value
        let rap = item?.rap ?? ownedRow?.rap
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Value").font(.caption).foregroundColor(Theme.muted)
                HStack(spacing: 6) {
                    Text(value.map { $0.formatted() } ?? "–")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(Theme.text)
                    if let ownedRow { TrendArrow(trend: ownedRow.valueTrend) }
                }
                if item?.hasValue == false {
                    Text("No Rolimons value, shown as RAP").font(.caption2).foregroundColor(Theme.faint)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("RAP").font(.caption).foregroundColor(Theme.muted)
                Text(rap.map { $0.formatted() } ?? "–")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Theme.muted)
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
            ValueHistoryView(name: item?.name ?? route.name, points: history)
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
        let sources = SnapshotStore.all().map { ItemHistory.Source(date: $0.takenAt, values: $0.values) }
            + MarketSnapshots.all().map { ItemHistory.Source(date: $0.takenAt, values: $0.values) }
        history = ItemHistory.series(for: route.id, sources: sources, current: item?.value ?? ownedRow?.value)
    }
}
