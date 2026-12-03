import SwiftUI

/// Opens the "ads for this trade" page from Trade Finder.
struct FinderAdsRoute: Hashable {
    let give: [Int64]
    let get: [Int64]
}

struct TradeFinderView: View {
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @EnvironmentObject private var thumbnails: ThumbnailStore
    @EnvironmentObject private var risk: RiskStore
    @EnvironmentObject private var router: Router
    @StateObject private var their = TheirInventoryModel()
    @State private var give: [PickedItem] = []
    @State private var get: [PickedItem] = []
    @State private var mode: FinderMode = .any
    @State private var target: FinderTarget = .fair
    @State private var pickingSide: TradeSide?
    @State private var changes: [Int64: Double] = [:]

    private let maxItems = TradeFinder.maxItemsPerSide

    var body: some View {
        List {
            side(.give, items: give, empty: "Pick items from your inventory.")
            side(.get, items: get, empty: "Add items, or tap a recommendation.")
            gapSection
            settings
            recommendations
            actions
        }
        .cardList()
        .darkNavigationBar("Trade Finder")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") { give = []; get = [] }.foregroundColor(Theme.accent)
            }
        }
        .sheet(item: $pickingSide) { side in
            Group {
                switch side {
                case .give:
                    OwnedItemPickerSheet(inventory: inventory, catalog: catalog,
                                         used: { id in give.filter { $0.item.id == id }.count }) { item in
                        if give.count < maxItems { give.append(PickedItem(item: item)) }
                    }
                case .get:
                    ItemPickerSheet(catalog: catalog) { item in
                        if get.count < maxItems { get.append(PickedItem(item: item)) }
                    }
                }
            }
            .environmentObject(thumbnails)
        }
        .task {
            await catalog.reload()
            await inventory.loadIfStale()
            changes = MarketSnapshots.recentChanges(MarketSnapshots.all())
        }
    }

    private func side(_ side: TradeSide, items: [PickedItem], empty: String) -> some View {
        Section {
            darkRow {
                HStack {
                    TotalsLine(label: "\(side.rawValue) · \(items.count)/\(maxItems)", items: items)
                    Spacer()
                    AddButton { pickingSide = side }
                        .disabled(items.count >= maxItems)
                        .opacity(items.count >= maxItems ? 0.4 : 1)
                }
            }
            if items.isEmpty { darkRow { note(empty) } }
            ForEach(items) { picked in
                darkRow {
                    PickedItemRow(picked: picked) {
                        if side == .give { give.removeAll { $0.id == picked.id } }
                        else { get.removeAll { $0.id == picked.id } }
                    }
                }
            }
        }
    }

    private var gapSection: some View {
        let status = TradeFinder.status(give: give.totalValue, get: get.totalValue, target: target)
        let goal = Double(give.totalValue) * (1 + target.range.lowerBound / 100)
        let fraction = goal > 0 ? min(1, Double(get.totalValue) / goal) : 0
        return Section {
            darkRow {
                VStack(alignment: .leading, spacing: 8) {
                    Text(statusText(status))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.text)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.cardRaised)
                            Capsule().fill(Theme.text.opacity(0.85))
                                .frame(width: geo.size.width * fraction)
                        }
                    }
                    .frame(height: 6)
                    Text("Target \(target.rawValue.lowercased()): \(Int(target.range.lowerBound))% to \(Int(target.range.upperBound))%")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func statusText(_ status: TradeFinder.Status) -> String {
        switch status {
        case .empty: return "Pick what you give"
        case let .needMore(n): return "Need ~\(n.formatted()) more"
        case let .onTarget(pct): return String(format: "On target (%+.0f%%)", pct)
        case let .overpaying(pct): return String(format: "Overpaying %.0f%%", pct)
        }
    }

    private var settings: some View {
        Section {
            darkRow {
                Picker("Mode", selection: $mode) {
                    ForEach(FinderMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            darkRow {
                Picker("Target", selection: $target) {
                    ForEach(FinderTarget.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            darkRow { TheirUsernameRow(model: their) }
        } header: {
            sectionTitle("Settings")
        }
    }

    private var recommendations: some View {
        let pool = their.inventory.map { catalogItems(of: $0, lookup: catalog.byId) } ?? catalog.items
        let list = TradeFinder.recommendations(give: give.map(\.item), get: get.map(\.item), pool: pool,
                                               mode: mode, target: target, recentChange: changes)
        return Section {
            if give.isEmpty {
                darkRow { note("Pick what you give to see recommendations.") }
            } else if get.count >= maxItems {
                darkRow { note("\"You get\" is full (\(maxItems) items).") }
            } else if list.isEmpty {
                emptyRow("scope", "Nothing fills the gap\(their.inventory == nil ? "" : " from their inventory") right now.")
            }
            ForEach(list) { rec in
                darkRow {
                    Button {
                        if get.count < maxItems { get.append(PickedItem(item: rec.item)) }
                    } label: {
                        RecommendationLine(rec: rec)
                    }
                    .buttonStyle(.plain)
                }
            }
        } header: {
            sectionTitle(their.inventory == nil ? "Recommendations" : "Recommendations from \(their.inventory!.username)")
        }
    }

    private var actions: some View {
        Section {
            darkRow {
                HStack(spacing: 10) {
                    actionButton("Find ads", symbol: "megaphone") {
                        router.path.append(FinderAdsRoute(give: give.map(\.item.id), get: get.map(\.item.id)))
                    }
                    .disabled(give.isEmpty || get.isEmpty)
                    actionButton("Check risk", symbol: "exclamationmark.shield") {
                        risk.clear()
                        give.forEach { risk.add($0.item, to: .give) }
                        get.forEach { risk.add($0.item, to: .get) }
                        router.path.append(AppSection.risk)
                    }
                    .disabled(give.isEmpty && get.isEmpty)
                }
            }
        }
    }

    private func actionButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .foregroundColor(Theme.text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Theme.cardRaised)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct RecommendationLine: View {
    let rec: FinderRecommendation

    var body: some View {
        HStack(spacing: 12) {
            ItemThumb(id: rec.item.id, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                Text(rec.item.name)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text("Demand \(ItemHistory.demandLabel(rec.item.demand))")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
                if !rec.tags.isEmpty {
                    HStack(spacing: 4) { ForEach(rec.tags, id: \.self) { TagPill(text: $0) } }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(rec.item.value.formatted())
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.text)
                Image(systemName: "plus.circle")
                    .foregroundColor(Theme.muted)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Ads offering an item I picked to get and requesting one I'd give.
struct FinderAdsView: View {
    let route: FinderAdsRoute
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @State private var ads: [TradeAd] = []
    @State private var loading = false
    @State private var loaded = false
    @State private var failures = 0

    var body: some View {
        List {
            Section {
                if loading && !loaded { PlaceholderRows() }
                if loaded && ads.isEmpty { emptyRow("megaphone", "No ads match this trade right now.") }
                if failures > 0 { darkRow { note("\(failures) source\(failures == 1 ? "" : "s") skipped.") } }
            }
            ForEach(ads) { ad in
                Section {
                    darkRow {
                        AdCard(ad: ad, catalog: catalog.byId, values: catalog.byId.mapValues(\.value),
                               owned: Set(inventory.state?.rows.map(\.assetId) ?? []))
                    }
                }
            }
        }
        .cardList()
        .refreshable { await load(force: true) }
        .darkNavigationBar("Matching Ads")
        .task {
            guard !loaded else { return }
            await load(force: false)
        }
    }

    private func load(force: Bool) async {
        guard !loading else { return }
        loading = true
        defer { loading = false; loaded = true }
        let ids = Array(Set(route.give)).sorted()
        let result = await RolimonsMarket.adsForItems(ids, maxAge: force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge)
        let found = TradeFinder.matchingAds(result.ads, give: Set(route.give), get: Set(route.get))
        withAnimation(Motion.standard) { ads = found }
        failures = result.failures
    }
}
