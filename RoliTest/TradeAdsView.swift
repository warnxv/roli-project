import SwiftUI

struct TradeAdsView: View {
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @State private var ads: RolimonsMarket.Cached<TradeAd>?
    @State private var errorMessage: String?
    /// nil shows all ads; otherwise only ads requesting this owned item.
    @State private var filterItem: Int64?
    @State private var loading = false

    private var owned: Set<Int64> { Set(inventory.state?.rows.map(\.assetId) ?? []) }
    private var values: [Int64: Int] { catalog.byId.mapValues(\.value) }

    private var shown: [TradeAd] {
        let all = ads?.entries ?? []
        guard let filterItem else { return Array(all.prefix(100)) }
        return Array(all.filter { $0.requests(filterItem) }.prefix(100))
    }

    var body: some View {
        List {
            Section {
                darkRow { filterMenu }
                if let errorMessage { darkRow { note("Couldn't load ads: \(errorMessage)") } }
            } footer: {
                if let ads {
                    Text("Updated \(ShortFormat.ago(ads.fetchedAt)) ago · \(shown.count) ads")
                        .font(.caption2)
                        .foregroundColor(Theme.faint)
                }
            }

            if ads != nil {
                if shown.isEmpty {
                    Section {
                        emptyRow("megaphone", filterItem == nil ? "No recent ads." : "No recent ads want this item.")
                    }
                }
                ForEach(shown) { ad in
                    Section {
                        darkRow { AdCard(ad: ad, catalog: catalog.byId, values: values, owned: owned) }
                    }
                }
            } else if loading {
                Section { PlaceholderRows() }
            }
        }
        .cardList()
        .refreshable { await load(force: true) }
        .darkNavigationBar("Trade Ads")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await load(force: true) }
                } label: {
                    if loading {
                        ProgressView().tint(Theme.text)
                    } else {
                        Image(systemName: "arrow.clockwise").foregroundColor(Theme.accent)
                    }
                }
                .disabled(loading)
            }
        }
        .task {
            await load(force: false)
            await inventory.loadIfStale()
        }
    }

    private var filterMenu: some View {
        Menu {
            Button("All ads") { filterItem = nil }
            if let rows = inventory.state?.rows, !rows.isEmpty {
                Section("Ads requesting my item") {
                    ForEach(rows) { row in
                        Button(row.name) { filterItem = row.assetId }
                    }
                }
            }
        } label: {
            HStack {
                Text("Show").font(.subheadline).foregroundColor(Theme.muted)
                Spacer()
                Text(filterItem.map { id in
                    inventory.state?.rows.first { $0.assetId == id }?.name ?? "Item \(id)"
                } ?? "All ads")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
            .contentShape(Rectangle())
        }
    }

    /// Pull-to-refresh and the refresh button reuse ads fetched in the last 60 seconds.
    private func load(force: Bool) async {
        guard !loading else { return }
        if force { Haptics.tap() }
        loading = true
        defer { loading = false }
        let maxAge = force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge
        await catalog.reload()
        do {
            let fresh = try await RolimonsMarket.recentAds(maxAge: maxAge)
            withAnimation(Motion.standard) { ads = fresh }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// One ad as a compact card: thumbnails with values, an arrow between the sides, totals and a badge.
struct AdCard: View {
    let ad: TradeAd
    let catalog: [Int64: CatalogItem]
    let values: [Int64: Int]
    let owned: Set<Int64>
    /// Replaces the default "+x%" badge (Trade Ad Matches shows overpay instead).
    var footer: AnyView? = nil
    var isNew = false

    var body: some View {
        let offerTotal = TradeAd.total(ad.offer, values: values)
        let requestTotal = TradeAd.total(ad.request, values: values)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ad.username)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                if isNew {
                    Text("New")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(Theme.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Theme.accent.opacity(0.14))
                        .clipShape(Capsule())
                }
                Spacer()
                Text(ShortFormat.ago(ad.postedAt))
                    .font(.caption)
                    .foregroundColor(Theme.faint)
            }

            sideRow("Offering", ad.offer)

            HStack(spacing: 8) {
                Rectangle().fill(Theme.divider).frame(height: 1)
                Image(systemName: "arrow.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.muted)
                Rectangle().fill(Theme.divider).frame(height: 1)
            }

            sideRow("Requesting", ad.request)

            if let footer {
                footer
            } else {
                HStack(spacing: 10) {
                    totalLabel("Offer", offerTotal)
                    totalLabel("Request", requestTotal)
                    Spacer()
                    if let pct = TradeAd.percentForTaker(offer: offerTotal, request: requestTotal) {
                        DifferenceBadge(percent: pct)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func sideRow(_ title: String, _ side: TradeAd.Side) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption2).foregroundColor(Theme.muted)
            if !side.items.isEmpty || side.robux > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(Array(side.items.enumerated()), id: \.offset) { _, id in
                            ItemLink(id: id, name: catalog[id]?.name ?? "Item \(id)", fill: false) {
                                tile(value: catalog[id]?.value) {
                                    ItemThumb(id: id, size: 46, outlined: owned.contains(id))
                                }
                            }
                        }
                        if side.robux > 0 {
                            tile(value: side.robux) {
                                Text("R$")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                    .frame(width: 46, height: 46)
                                    .background(Theme.cardRaised)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                }
            }
            if !side.tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(side.tags, id: \.self) { tag in
                        Text(TradeAd.tagNames[tag] ?? "Tag \(tag)")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(Theme.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Theme.cardRaised)
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private func tile<Thumb: View>(value: Int?, @ViewBuilder thumb: () -> Thumb) -> some View {
        VStack(spacing: 3) {
            thumb()
            Text(value.map(ShortFormat.number) ?? "–")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Theme.muted)
        }
    }

    private func totalLabel(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundColor(Theme.faint)
            Text(value > 0 ? value.formatted() : "–")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundColor(Theme.text)
        }
    }
}

/// "+12%" / "-8%" for whoever takes the ad. The only non-arrow use of green and red, as requested.
struct DifferenceBadge: View {
    let percent: Double

    var body: some View {
        let rounded = percent.rounded()
        let color: Color = rounded > 0 ? Theme.up : (rounded < 0 ? Theme.down : Theme.muted)
        Text(rounded == 0 ? "0%" : String(format: "%+.0f%%", rounded))
            .font(.caption.weight(.semibold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
    }
}
