import Charts
import SwiftUI

struct ItemDetailView: View {
    let route: ItemRoute
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @State private var thumbnail: String?
    @State private var history: [ItemHistory.Point] = []
    @State private var selected: ItemHistory.Point?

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
            RemoteImage(url: thumbnail ?? ownedRow?.thumbnailURL)
                .frame(width: 84, height: 84)
                .background(Theme.cardRaised)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Value history").font(.caption).foregroundColor(Theme.muted)
                Spacer()
                if let point = selected ?? history.last {
                    Text("\(point.value.formatted()) · \(point.date.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundColor(Theme.text)
                }
            }

            if history.count >= 2 {
                chart.frame(height: 200)
                recentTable
            } else {
                note("Not enough history yet. Points are added from your snapshots as values are recorded.")
            }
        }
        .card()
    }

    private var chart: some View {
        Chart {
            ForEach(history) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(Theme.text)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let selected {
                RuleMark(x: .value("Date", selected.date))
                    .foregroundStyle(Theme.faint)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                PointMark(x: .value("Date", selected.date), y: .value("Value", selected.value))
                    .foregroundStyle(Theme.text)
                    .symbolSize(80)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Theme.divider)
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Theme.divider)
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { drag in
                                let x = drag.location.x - geo[proxy.plotAreaFrame].origin.x
                                guard let date: Date = proxy.value(atX: x) else { return }
                                selected = history.min {
                                    abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
                                }
                            }
                            .onEnded { _ in selected = nil }
                    )
            }
        }
    }

    /// The latest recorded values as a small table.
    private var recentTable: some View {
        VStack(spacing: 6) {
            ForEach(Array(history.suffix(6).reversed())) { point in
                HStack {
                    Text(point.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundColor(Theme.muted)
                    Spacer()
                    Text(point.value.formatted()).font(.caption).foregroundColor(Theme.text)
                }
            }
        }
        .padding(.top, 4)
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
        thumbnail = await ThumbnailCache.url(for: route.id)
    }
}
