import SwiftUI

/// Ads that request an item I own, ranked by how much they overpay.
struct AdMatchesView: View {
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @State private var matches: [AdMatch] = []
    @State private var fetchedAt: Date?
    @State private var failures = 0
    @State private var loading = false
    @State private var loaded = false
    @State private var alertsOn = AdAlertStore.load().enabled
    @State private var alertNote: String?
    /// Ads already seen before this visit; anything else gets a "New" badge.
    @State private var seenBefore = AdMatchSeen.load()

    private var owned: Set<Int64> { Set(inventory.state?.rows.map(\.assetId) ?? []) }

    var body: some View {
        List {
            Section {
                darkRow {
                    Toggle(isOn: Binding(get: { alertsOn }, set: { setAlerts($0) })) {
                        Text("Notify me about new ads").font(.subheadline).foregroundColor(Theme.text)
                    }
                    .tint(Theme.accent)
                }
                if let alertNote { darkRow { note(alertNote) } }
            } footer: {
                Text("Checks in the background when iOS allows it (usually every 15+ minutes).")
                    .font(.caption2).foregroundColor(Theme.faint)
            }
            Section {
                if loading && !loaded {
                    PlaceholderRows()
                } else if loaded && matches.isEmpty {
                    emptyRow("tray", owned.isEmpty ? "Your inventory hasn't loaded yet." : "No ads want your items right now.")
                }
                if failures > 0 {
                    darkRow { note("\(failures) source\(failures == 1 ? "" : "s") couldn't be read and were skipped.") }
                }
            } footer: {
                if let fetchedAt {
                    Text("Updated \(ShortFormat.ago(fetchedAt)) ago · \(matches.count) ads")
                        .font(.caption2)
                        .foregroundColor(Theme.faint)
                }
            }
            ForEach(matches) { match in
                Section {
                    darkRow {
                        AdCard(ad: match.ad, catalog: catalog.byId, values: catalog.byId.mapValues(\.value),
                               owned: owned, footer: AnyView(OverpayFooter(match: match)),
                               isNew: !seenBefore.contains(match.id))
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .cardList()
        .refreshable { await load(force: true) }
        .onDisappear { AdMatchSeen.save(seenBefore.union(matches.map(\.id))) }
        .darkNavigationBar("Trade Ad Matches")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { Task { await load(force: true) } } label: {
                    if loading { ProgressView().tint(Theme.text) }
                    else { Image(systemName: "arrow.clockwise").foregroundColor(Theme.accent) }
                }
                .disabled(loading)
            }
        }
        .task {
            guard !loaded else { return }
            await inventory.loadIfStale()
            await load(force: false)
        }
    }

    private func setAlerts(_ on: Bool) {
        alertsOn = on
        Task {
            if on {
                let granted = await AdAlerts.enable()
                alertsOn = granted
                alertNote = granted ? nil : "Notifications are off for RoliTest in iPhone Settings."
            } else {
                AdAlerts.disable()
                alertNote = nil
            }
        }
    }

    private func load(force: Bool) async {
        guard !loading else { return }
        if force { Haptics.tap() }
        loading = true
        defer { loading = false; loaded = true }
        await catalog.reload()
        // Item pages stay cached for 5 min normally, 60 s on a manual refresh.
        let maxAge = force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge
        let ids = Array(owned).sorted()
        let result = await RolimonsMarket.adsForItems(ids, maxAge: maxAge)
        let found = AdMatch.find(in: result.ads, owned: owned, values: catalog.byId.mapValues(\.value))
        withAnimation(Motion.standard) { matches = found }
        failures = result.failures
        fetchedAt = result.fetchedAt
    }
}

private struct OverpayFooter: View {
    let match: AdMatch

    var body: some View {
        HStack(spacing: 10) {
            label("Offer", match.offerTotal.formatted())
            label("Your items", match.requestTotal.formatted())
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text((match.overpay >= 0 ? "+" : "") + match.overpay.formatted())
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Theme.text)
                DifferenceBadge(percent: match.percent)
            }
        }
    }

    private func label(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundColor(Theme.faint)
            Text(value).font(.caption.weight(.semibold)).foregroundColor(Theme.text)
        }
    }
}
