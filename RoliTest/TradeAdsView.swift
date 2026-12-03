import SwiftUI

struct TradeAdsView: View {
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @State private var ads: RolimonsMarket.Cached<TradeAd>?
    @State private var errorMessage: String?
    @State private var onlyMine = false
    @State private var loading = false

    private var owned: Set<Int64> { Set(inventory.state?.rows.map(\.assetId) ?? []) }

    private var shown: [TradeAd] {
        let all = ads?.entries ?? []
        return Array((onlyMine ? all.filter { $0.involves(owned) } : all).prefix(100))
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            List {
                darkRow {
                    Toggle(isOn: $onlyMine) {
                        Text("Only ads with items I own").font(.subheadline).foregroundColor(Theme.text)
                    }
                    .tint(Theme.muted)
                }
                if onlyMine && inventory.state == nil {
                    darkRow { note("Your inventory hasn't loaded yet.") }
                }
                if let ads {
                    darkRow {
                        HStack(spacing: 0) {
                            Text("Updated ")
                            Text(ads.fetchedAt, style: .relative)
                            Text(" ago · \(shown.count) ads")
                        }
                        .font(.caption2).foregroundColor(Theme.muted)
                    }
                    if shown.isEmpty { darkRow { note(onlyMine ? "No recent ads involve your items." : "No recent ads.") } }
                    ForEach(shown) { ad in
                        darkRow { AdRow(ad: ad, catalog: catalog.byId, owned: owned) }
                    }
                } else if loading {
                    darkRow { ProgressView().tint(Theme.muted) }
                }
                if let errorMessage { darkRow { note("Couldn't load ads: \(errorMessage)") } }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await load(force: true) }
        }
        .darkNavigationBar("Trade Ads")
        .task {
            await load(force: false)
            await inventory.loadIfStale()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(Theme.muted)
    }

    private func load(force: Bool) async {
        loading = true
        defer { loading = false }
        let maxAge = force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge
        await catalog.reload()
        do {
            ads = try await RolimonsMarket.recentAds(maxAge: maxAge)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct AdRow: View {
    let ad: TradeAd
    let catalog: [Int64: CatalogItem]
    let owned: Set<Int64>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text(ad.username).foregroundColor(Theme.text)
                Text(" · ")
                Text(ad.postedAt, style: .relative)
                Text(" ago")
            }
            .font(.caption)
            .foregroundColor(Theme.muted)

            side("Offering", ad.offer)
            side("Requesting", ad.request)
        }
        .padding(.vertical, 6)
    }

    private func side(_ title: String, _ side: TradeAd.Side) -> some View {
        let total = side.items.reduce(0) { $0 + (catalog[$1]?.value ?? 0) } + side.robux
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.caption).foregroundColor(Theme.muted)
                Spacer()
                if total > 0 {
                    Text("Total \(total.formatted())").font(.caption).foregroundColor(Theme.muted)
                }
            }
            ForEach(Array(side.items.enumerated()), id: \.offset) { _, id in
                HStack {
                    Text(catalog[id]?.name ?? "Item \(id)")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    if owned.contains(id) {
                        Text("owned").font(.caption2).foregroundColor(Theme.muted)
                    }
                    Spacer()
                    Text(catalog[id].map { $0.value.formatted() } ?? "–")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Theme.text)
                }
            }
            if side.robux > 0 {
                HStack {
                    Text("Robux").font(.system(size: 14)).foregroundColor(Theme.text)
                    Spacer()
                    Text(side.robux.formatted()).font(.system(size: 14, weight: .medium)).foregroundColor(Theme.text)
                }
            }
            if !side.tags.isEmpty {
                Text(side.tags.map { TradeAd.tagNames[$0] ?? "Tag \($0)" }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
        }
    }
}
