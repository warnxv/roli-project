import SwiftUI

struct MarketPulseView: View {
    @EnvironmentObject private var catalog: ItemCatalog
    @State private var snapshots: [MarketSnapshot] = []
    @State private var activity: RolimonsMarket.Cached<MarketActivity>?
    @State private var activityError: String?
    @State private var loading = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            List {
                movesSection
                projectedSection
                activitySection
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await load(force: true) }
        }
        .darkNavigationBar("Market Pulse")
        .task { await load(force: false) }
    }

    // MARK: Sections

    @ViewBuilder
    private var movesSection: some View {
        heading("Biggest value changes")
        if snapshots.count >= 2 {
            let old = snapshots[snapshots.count - 2], new = snapshots[snapshots.count - 1]
            darkRow { note("Since \(old.takenAt.formatted(date: .abbreviated, time: .shortened))") }
            let moves = MarketSnapshots.biggestMoves(from: old, to: new)
            if moves.isEmpty { darkRow { note("No value changes.") } }
            ForEach(moves) { move in
                darkRow {
                    HStack {
                        Text(move.name).font(.system(size: 15)).foregroundColor(Theme.text).lineLimit(2)
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(spacing: 4) {
                                TrendArrow(trend: Trend.between(old: move.old, new: move.new))
                                Text(move.new.formatted()).font(.system(size: 15, weight: .medium)).foregroundColor(Theme.text)
                            }
                            Text("was \(move.old.formatted()) (\(String(format: "%+.1f%%", move.percent)))")
                                .font(.caption).foregroundColor(Theme.muted)
                        }
                    }
                }
            }
        } else {
            darkRow { note("Needs two saved item-list snapshots. One is saved each time Rolimons values change, so check back later.") }
        }
    }

    @ViewBuilder
    private var projectedSection: some View {
        heading("Newly projected")
        if snapshots.count >= 2 {
            let ids = MarketSnapshots.newlyProjected(from: snapshots[snapshots.count - 2], to: snapshots[snapshots.count - 1])
            if ids.isEmpty { darkRow { note("None.") } }
            ForEach(ids, id: \.self) { id in
                darkRow {
                    Text(snapshots.last?.names[id] ?? "Item \(id)")
                        .font(.system(size: 15)).foregroundColor(Theme.text)
                }
            }
        } else {
            darkRow { note("Needs two snapshots.") }
        }
    }

    @ViewBuilder
    private var activitySection: some View {
        heading("Recent activity")
        if let activity {
            if activity.entries.isEmpty { darkRow { note("No recent activity.") } }
            ForEach(activity.entries) { entry in
                darkRow {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(catalog.byId[entry.assetId]?.name ?? "Item \(entry.assetId)")
                                .font(.system(size: 15)).foregroundColor(Theme.text).lineLimit(2)
                            HStack(spacing: 0) {
                                Text(entry.date, style: .relative)
                                Text(" ago")
                            }
                            .font(.caption2).foregroundColor(Theme.muted)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(entry.amount.formatted()).font(.system(size: 15, weight: .medium)).foregroundColor(Theme.text)
                            Text(entry.label).font(.caption).foregroundColor(Theme.muted)
                        }
                    }
                }
            }
        } else if loading {
            darkRow { ProgressView().tint(Theme.muted) }
        }
        if let activityError { darkRow { note("Couldn't load activity: \(activityError)") } }
    }

    // MARK: Helpers

    private func heading(_ title: String) -> some View {
        darkRow {
            Text(title).font(.caption).foregroundColor(Theme.muted).padding(.top, 10)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(Theme.muted)
    }

    /// Uses cached data unless it is older than the cache window (or a minute, when pulled to refresh).
    private func load(force: Bool) async {
        loading = true
        defer { loading = false }
        let maxAge = force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge
        await catalog.reload(maxAge: maxAge)   // also records a market snapshot when values changed
        snapshots = MarketSnapshots.all()
        do {
            activity = try await RolimonsMarket.recentActivity(maxAge: maxAge)
            activityError = nil
        } catch {
            activityError = error.localizedDescription
        }
    }
}
