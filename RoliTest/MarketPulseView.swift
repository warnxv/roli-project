import SwiftUI

struct MarketPulseView: View {
    @EnvironmentObject private var catalog: ItemCatalog
    @State private var snapshots: [MarketSnapshot] = []
    @State private var activity: RolimonsMarket.Cached<MarketActivity>?
    @State private var activityError: String?
    @State private var loading = false

    private var lastTwo: (old: MarketSnapshot, new: MarketSnapshot)? {
        snapshots.count >= 2 ? (snapshots[snapshots.count - 2], snapshots[snapshots.count - 1]) : nil
    }

    var body: some View {
        List {
            movesSection
            projectedSection
            activitySection
        }
        .cardList()
        .refreshable { await load(force: true) }
        .darkNavigationBar("Market Pulse")
        .task { await load(force: false) }
    }

    private var movesSection: some View {
        Section {
            if let pair = lastTwo {
                let moves = MarketSnapshots.biggestMoves(from: pair.old, to: pair.new)
                if moves.isEmpty { emptyRow("waveform.path.ecg", "No value changes.") }
                ForEach(moves) { move in
                    darkRow {
                        ItemLink(id: Int64(move.id) ?? 0, name: move.name) {
                            HStack(spacing: 12) {
                                ItemThumb(id: Int64(move.id) ?? 0, size: 38)
                                Text(move.name).font(.system(size: 15)).foregroundColor(Theme.text).lineLimit(2)
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 2) {
                                    HStack(spacing: 4) {
                                        TrendArrow(trend: Trend.between(old: move.old, new: move.new))
                                        Text(move.new.formatted())
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(Theme.text)
                                    }
                                    Text("was \(move.old.formatted()) (\(String(format: "%+.1f%%", move.percent)))")
                                        .font(.caption).foregroundColor(Theme.muted)
                                }
                            }
                        }
                    }
                }
            } else {
                darkRow { note("Needs two saved item-list snapshots. One is saved each time Rolimons values change, so check back later.") }
            }
        } header: {
            if let pair = lastTwo {
                sectionTitle("Biggest value changes since \(pair.old.takenAt.formatted(date: .abbreviated, time: .shortened))")
            } else {
                sectionTitle("Biggest value changes")
            }
        }
    }

    private var projectedSection: some View {
        Section {
            if let pair = lastTwo {
                let ids = MarketSnapshots.newlyProjected(from: pair.old, to: pair.new)
                if ids.isEmpty { darkRow { note("None.") } }
                ForEach(ids, id: \.self) { id in
                    let name = pair.new.names[id] ?? "Item \(id)"
                    darkRow {
                        ItemLink(id: Int64(id) ?? 0, name: name) {
                            HStack(spacing: 12) {
                                ItemThumb(id: Int64(id) ?? 0, size: 38)
                                Text(name).font(.system(size: 15)).foregroundColor(Theme.text)
                            }
                        }
                    }
                }
            } else {
                darkRow { note("Needs two snapshots.") }
            }
        } header: {
            sectionTitle("Newly projected")
        }
    }

    private var activitySection: some View {
        Section {
            if let activity {
                if activity.entries.isEmpty { emptyRow("clock", "No recent activity.") }
                ForEach(activity.entries) { entry in
                    let name = catalog.byId[entry.assetId]?.name ?? "Item \(entry.assetId)"
                    darkRow {
                        ItemLink(id: entry.assetId, name: name) {
                            HStack(spacing: 12) {
                                ItemThumb(id: entry.assetId, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(name).font(.system(size: 15)).foregroundColor(Theme.text).lineLimit(2)
                                    HStack(spacing: 0) {
                                        Text(entry.date, style: .relative)
                                        Text(" ago")
                                    }
                                    .font(.caption2).foregroundColor(Theme.faint)
                                }
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(entry.amount.formatted())
                                        .font(.system(size: 15, weight: .medium)).foregroundColor(Theme.text)
                                    Text(entry.label).font(.caption).foregroundColor(Theme.muted)
                                }
                            }
                        }
                    }
                }
            } else if loading {
                PlaceholderRows()
            }
            if let activityError { darkRow { note("Couldn't load activity: \(activityError)") } }
        } header: {
            sectionTitle("Recent activity")
        }
    }

    /// Uses cached data unless it is older than the cache window (or a minute, when pulled to refresh).
    private func load(force: Bool) async {
        if force { Haptics.tap() }
        loading = true
        defer { loading = false }
        let maxAge = force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge
        await catalog.reload(maxAge: maxAge)   // also records a market snapshot when values changed
        snapshots = MarketSnapshots.all()
        do {
            let fresh = try await RolimonsMarket.recentActivity(maxAge: maxAge)
            withAnimation(Motion.standard) { activity = fresh }
            activityError = nil
        } catch {
            activityError = error.localizedDescription
        }
    }
}
